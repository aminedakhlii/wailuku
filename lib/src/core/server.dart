import 'dart:async';
import 'dart:io';

import '../http/request.dart';
import '../utils/hot_reload.dart';
import 'router.dart';

/// Main entry point for creating HTTP applications with Wailuku.
class WailukuServer {
  HttpServer? _server;
  Router? _router;
  HotReload? _hotReload;
  StreamSubscription<HttpRequest>? _requestSubscription;

  final List<Middleware> _globalMiddleware = [];
  final Map<String, List<Middleware>> _pathMiddleware = {};
  final Map<String, Map<String, List<dynamic>>> _routes = {};

  /// Max request body size in bytes (default 1 MiB).
  final int maxBodyBytes;

  /// Creates a new [WailukuServer].
  WailukuServer({this.maxBodyBytes = Request.defaultMaxBodyBytes});

  /// The bound address, if listening.
  InternetAddress? get address => _server?.address;

  /// The bound port, if listening.
  int? get port => _server?.port;

  /// Whether the server is currently listening.
  bool get isListening => _server != null;

  /// Adds a global middleware function.
  void use(Middleware middleware) {
    _globalMiddleware.add(middleware);
    _router?.use(middleware);
  }

  /// Adds a path-specific middleware function (matched by route template).
  void usePath(String path, Middleware middleware) {
    _pathMiddleware.putIfAbsent(path, () => []).add(middleware);
    _router?.usePath(path, middleware);
  }

  void get(String path, [dynamic middleware, Handler? handler]) {
    _register('GET', path, middleware, handler);
  }

  void post(String path, [dynamic middleware, Handler? handler]) {
    _register('POST', path, middleware, handler);
  }

  void put(String path, [dynamic middleware, Handler? handler]) {
    _register('PUT', path, middleware, handler);
  }

  void patch(String path, [dynamic middleware, Handler? handler]) {
    _register('PATCH', path, middleware, handler);
  }

  void delete(String path, [dynamic middleware, Handler? handler]) {
    _register('DELETE', path, middleware, handler);
  }

  void _register(
    String method,
    String path,
    dynamic middleware,
    Handler? handler,
  ) {
    var mw = middleware;
    var h = handler;
    if (h == null) {
      if (mw is Handler) {
        h = mw;
        mw = null;
      } else {
        throw ArgumentError('Handler must be provided');
      }
    }
    _routes.putIfAbsent(method, () => {})[path] = [mw, h];
    _router?.register(method, path, mw, h);
  }

  /// Starts the HTTP server.
  ///
  /// [hotReload] enables process-level restart on Dart file changes.
  /// Defaults to `false` (safe for production). When enabled, [entryPoint]
  /// defaults to [Platform.script].
  Future<void> listen(
    String address,
    int port, {
    bool hotReload = false,
    String? entryPoint,
    bool shared = false,
  }) async {
    if (hotReload) {
      entryPoint ??= Platform.script.toFilePath();
      if (entryPoint.isEmpty) {
        throw ArgumentError(
          'entryPoint must be provided when hotReload is enabled '
          'and Platform.script is unavailable',
        );
      }
    }
    await _startServer(address, port, hotReload, entryPoint, shared);
  }

  Future<void> _startServer(
    String address,
    int port,
    bool hotReload,
    String? entryPoint,
    bool shared,
  ) async {
    await _requestSubscription?.cancel();
    _requestSubscription = null;

    if (_server != null) {
      await _server!.close(force: true);
      _server = null;
    }

    _router = Router();

    for (final middleware in _globalMiddleware) {
      _router!.use(middleware);
    }
    for (final entry in _pathMiddleware.entries) {
      for (final middleware in entry.value) {
        _router!.usePath(entry.key, middleware);
      }
    }
    for (final methodEntry in _routes.entries) {
      for (final routeEntry in methodEntry.value.entries) {
        final routeData = routeEntry.value;
        _router!.register(
          methodEntry.key,
          routeEntry.key,
          routeData[0],
          routeData[1] as Handler,
        );
      }
    }

    _server = await HttpServer.bind(address, port, shared: shared);
    print('Server running on http://$address:$port');

    if (hotReload && _hotReload == null) {
      _hotReload = HotReload(entryPoint: entryPoint!);
      await _hotReload!.start();
    }

    _requestSubscription = _server!.listen((request) {
      _router!.route(request, maxBodyBytes: maxBodyBytes);
    });
  }

  /// Stops the server and any hot-reload watchers.
  Future<void> close() async {
    await _requestSubscription?.cancel();
    _requestSubscription = null;

    if (_hotReload != null) {
      await _hotReload!.stop();
      _hotReload = null;
    }
    if (_server != null) {
      await _server!.close(force: true);
      _server = null;
    }
  }
}
