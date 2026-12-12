import 'dart:async';
import 'dart:io';

import '../http/request.dart';
import '../http/response.dart';

/// Result of compiling a route pattern into a regex + param names.
class RoutePattern {
  final RegExp regex;
  final List<String> paramNames;
  final bool isStatic;

  RoutePattern(this.regex, this.paramNames, {this.isStatic = false});
}

typedef Middleware = FutureOr<void> Function(
  Request req,
  Response res,
  Future<void> Function() next,
);

typedef Handler = FutureOr<void> Function(Request req, Response res);

/// Routes HTTP requests to handlers and runs middleware.
class Router {
  final List<Middleware> _middleware = [];
  final Map<String, List<Middleware>> _pathMiddlewares = {};

  /// Exact static routes: method -> path -> handler
  final Map<String, Map<String, Handler>> _staticRoutes = {};

  /// Parameterized routes kept in registration order for matching.
  final List<_ParamRoute> _paramRoutes = [];

  /// Compiled patterns keyed by path template.
  final Map<String, RoutePattern> _routePatterns = {};

  void use(Middleware middleware) {
    _middleware.add(middleware);
  }

  void usePath(String path, Middleware middleware) {
    _pathMiddlewares.putIfAbsent(path, () => []).add(middleware);
  }

  RoutePattern _parseRoutePattern(String pattern) {
    final segments = pattern.split('/');
    final paramNames = <String>[];
    final regexParts = <String>[];
    var isStatic = true;

    for (final segment in segments) {
      if (segment.startsWith(':') && segment.length > 1) {
        isStatic = false;
        paramNames.add(segment.substring(1));
        regexParts.add('([^/]+)');
      } else {
        regexParts.add(RegExp.escape(segment));
      }
    }

    return RoutePattern(
      RegExp('^${regexParts.join('/')}\$'),
      paramNames,
      isStatic: isStatic,
    );
  }

  /// Registers a route. [middleware] may be a single [Middleware], a
  /// `List<Middleware>`, or null.
  void register(
    String method,
    String path,
    dynamic middleware,
    Handler handler,
  ) {
    final routePattern = _parseRoutePattern(path);
    _routePatterns[path] = routePattern;

    if (routePattern.isStatic) {
      _staticRoutes.putIfAbsent(method, () => {})[path] = handler;
    } else {
      _paramRoutes.removeWhere((r) => r.method == method && r.path == path);
      _paramRoutes.add(_ParamRoute(method, path, routePattern, handler));
    }

    if (middleware != null) {
      final list = <Middleware>[];
      if (middleware is List) {
        for (final m in middleware) {
          list.add(_wrapMiddleware(m));
        }
      } else {
        list.add(_wrapMiddleware(middleware));
      }
      _pathMiddlewares.putIfAbsent(path, () => []).addAll(list);
    }
  }

  /// Adapts Express-style `(req, res, next)` callbacks to [Middleware].
  static Middleware _wrapMiddleware(dynamic middleware) {
    if (middleware is Middleware) return middleware;
    return (Request req, Response res, Future<void> Function() next) async {
      final result = middleware(req, res, next);
      if (result is Future) await result;
    };
  }

  Future<void> route(HttpRequest httpRequest, {int? maxBodyBytes}) async {
    final response = Response(httpRequest.response);
    final path = httpRequest.uri.path;
    final method = httpRequest.method;

    try {
      final match = _matchRoute(method, path);

      if (match == null) {
        if (_pathExists(path)) {
          response.statusCode = HttpStatus.methodNotAllowed;
          response.header(HttpHeaders.allowHeader, _allowedMethods(path));
          response.send('Method Not Allowed');
        } else {
          response.statusCode = HttpStatus.notFound;
          response.send('Not Found');
        }
        return;
      }

      final request = Request(
        httpRequest,
        params: match.params,
        maxBodyBytes: maxBodyBytes ?? Request.defaultMaxBodyBytes,
      );

      final routeMiddleware = _collectPathMiddleware(match.path, path);
      final chain = <Middleware>[..._middleware, ...routeMiddleware];

      await _runChain(request, response, chain, () async {
        await _handleRequest(request, response, match.handler);
      });
    } on PayloadTooLargeException {
      if (!response.isClosed) {
        response.statusCode = HttpStatus.requestEntityTooLarge;
        response.send('Payload Too Large');
      }
    } catch (e, st) {
      stderr.writeln('Unhandled error: $e\n$st');
      if (!response.isClosed) {
        response.statusCode = HttpStatus.internalServerError;
        response.send('Internal Server Error');
      }
    }
  }

  /// Path middleware for the matched route template plus prefix mounts.
  List<Middleware> _collectPathMiddleware(
    String matchedRoute,
    String requestPath,
  ) {
    final result = <Middleware>[];
    final seen = <Middleware>{};

    void addAll(List<Middleware>? list) {
      if (list == null) return;
      for (final m in list) {
        if (seen.add(m)) result.add(m);
      }
    }

    addAll(_pathMiddlewares[matchedRoute]);

    for (final entry in _pathMiddlewares.entries) {
      if (entry.key == matchedRoute) continue;
      final mount = entry.key;
      if (requestPath == mount ||
          requestPath.startsWith(mount.endsWith('/') ? mount : '$mount/')) {
        addAll(entry.value);
      }
    }
    return result;
  }

  _MatchedRoute? _matchRoute(String method, String path) {
    final staticHandler = _staticRoutes[method]?[path];
    if (staticHandler != null) {
      return _MatchedRoute(path, const {}, staticHandler);
    }

    for (final route in _paramRoutes) {
      if (route.method != method) continue;
      final match = route.pattern.regex.firstMatch(path);
      if (match == null) continue;

      final params = <String, String>{};
      for (var i = 0; i < route.pattern.paramNames.length; i++) {
        params[route.pattern.paramNames[i]] = match.group(i + 1)!;
      }
      return _MatchedRoute(route.path, params, route.handler);
    }
    return null;
  }

  bool _pathExists(String path) {
    for (final methodRoutes in _staticRoutes.values) {
      if (methodRoutes.containsKey(path)) return true;
    }
    for (final route in _paramRoutes) {
      if (route.pattern.regex.hasMatch(path)) return true;
    }
    return false;
  }

  String _allowedMethods(String path) {
    final methods = <String>{};
    for (final entry in _staticRoutes.entries) {
      if (entry.value.containsKey(path)) methods.add(entry.key);
    }
    for (final route in _paramRoutes) {
      if (route.pattern.regex.hasMatch(path)) methods.add(route.method);
    }
    return methods.join(', ');
  }

  Future<void> _handleRequest(
    Request request,
    Response response,
    Handler handler,
  ) async {
    if (['POST', 'PUT', 'PATCH', 'DELETE'].contains(request.method) &&
        !request.isBodyParsed) {
      try {
        await request.parseBody();
      } on PayloadTooLargeException {
        rethrow;
      } catch (_) {
        response.statusCode = HttpStatus.badRequest;
        response.send('Bad Request');
        return;
      }
    }
    await handler(request, response);
  }

  Future<void> _runChain(
    Request request,
    Response response,
    List<Middleware> chain,
    Future<void> Function() finalHandler,
  ) async {
    var index = 0;

    Future<void> next() async {
      if (response.isClosed) return;
      if (index >= chain.length) {
        await finalHandler();
        return;
      }
      final middleware = chain[index++];
      await middleware(request, response, next);
    }

    await next();
  }
}

class _ParamRoute {
  final String method;
  final String path;
  final RoutePattern pattern;
  final Handler handler;

  _ParamRoute(this.method, this.path, this.pattern, this.handler);
}

class _MatchedRoute {
  final String path;
  final Map<String, String> params;
  final Handler handler;

  _MatchedRoute(this.path, this.params, this.handler);
}
