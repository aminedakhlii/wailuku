import 'dart:convert';
import 'dart:io';

/// Exception thrown when the request body exceeds [Request.maxBodyBytes].
class PayloadTooLargeException implements Exception {
  final int maxBytes;
  PayloadTooLargeException(this.maxBytes);

  @override
  String toString() =>
      'PayloadTooLargeException: body exceeds $maxBytes bytes';
}

/// A class that wraps an HTTP request and provides convenient access to its data.
///
/// The Request class provides:
/// - Access to query parameters
/// - Parsing of request body for different content types
/// - Access to the underlying HttpRequest
class Request {
  /// Default max body size (1 MiB). Override per-request via [maxBodyBytes].
  static const int defaultMaxBodyBytes = 1 << 20;

  /// The underlying HTTP request object.
  final HttpRequest _request;

  /// Query parameters extracted from the request URL.
  late final Map<String, String> query;

  /// Route parameters extracted from the URL path.
  final Map<String, String> params;

  /// Maximum allowed body size in bytes for [parseBody].
  final int maxBodyBytes;

  dynamic _body;
  bool _bodyParsed = false;

  /// The parsed request body, or `null` if not parsed / empty / unsupported.
  dynamic get body => _body;

  /// Whether [parseBody] has already been attempted.
  bool get isBodyParsed => _bodyParsed;

  /// The HTTP method of the request (GET, POST, PUT, DELETE, etc.)
  String get method => _request.method;

  /// The request path (no query string).
  String get path => _request.uri.path;

  /// Get all headers from the request.
  Map<String, String> get headers {
    final result = <String, String>{};
    _request.headers.forEach((name, values) {
      result[name] = values.join(',');
    });
    return result;
  }

  /// Creates a new Request instance from an HttpRequest.
  Request(
    this._request, {
    Map<String, String>? params,
    this.maxBodyBytes = defaultMaxBodyBytes,
  }) : params = params ?? {} {
    if (_request.uri.queryParameters.isEmpty &&
        _request.uri.query.isNotEmpty) {
      query = Uri.splitQueryString(_request.uri.query);
    } else {
      query = Map<String, String>.unmodifiable(_request.uri.queryParameters);
    }
  }

  /// Gets a query parameter value.
  String? getQuery(String key) => query[key];

  /// Gets a route parameter value.
  String? getParam(String key) => params[key];

  /// Parses the request body based on its content type.
  ///
  /// Supported types:
  /// - application/json
  /// - application/x-www-form-urlencoded
  /// - multipart/form-data (text fields only; use FileUtils for files)
  ///
  /// Throws [PayloadTooLargeException] when the body exceeds [maxBodyBytes].
  Future<void> parseBody() async {
    if (_bodyParsed) return;
    _bodyParsed = true;

    if (_request.headers.contentType == null) {
      _body = null;
      return;
    }

    final contentLength = _request.headers.contentLength;
    if (contentLength >= 0 && contentLength > maxBodyBytes) {
      throw PayloadTooLargeException(maxBodyBytes);
    }

    final contentType = _request.headers.contentType!;

    try {
      if (contentType.mimeType == 'application/json') {
        final content = await _readLimitedString();
        _body = content.isNotEmpty ? jsonDecode(content) : null;
      } else if (contentType.mimeType ==
          'application/x-www-form-urlencoded') {
        final content = await _readLimitedString();
        _body = Uri.splitQueryString(content);
      } else if (contentType.mimeType == 'multipart/form-data') {
        _body = await _parseMultipartTextFields(contentType);
      } else {
        // Consume the stream so the connection stays healthy.
        await _readLimitedString();
        _body = null;
      }
    } on PayloadTooLargeException {
      rethrow;
    } catch (_) {
      _body = null;
      rethrow;
    }
  }

  Future<String> _readLimitedString() async {
    final buffer = StringBuffer();
    var total = 0;
    await for (final chunk in utf8.decoder.bind(_request)) {
      total += chunk.length;
      if (total > maxBodyBytes) {
        throw PayloadTooLargeException(maxBodyBytes);
      }
      buffer.write(chunk);
    }
    return buffer.toString();
  }

  Future<Map<String, dynamic>> _parseMultipartTextFields(
    ContentType contentType,
  ) async {
    final boundary = contentType.parameters['boundary'];
    if (boundary == null) {
      throw const FormatException('Missing multipart boundary');
    }

    final formData = <String, dynamic>{};
    final content = await _readLimitedString();
    final parts = content.split('--$boundary');

    for (final part in parts) {
      if (part.trim().isEmpty || part.trim() == '--') continue;

      final lines = part.split('\r\n');
      final headers = <String, String>{};
      var contentStart = 0;

      for (var i = 0; i < lines.length; i++) {
        if (lines[i].isEmpty) {
          contentStart = i + 1;
          break;
        }
        final header = lines[i].split(':');
        if (header.length >= 2) {
          headers[header[0].trim().toLowerCase()] =
              header.sublist(1).join(':').trim();
        }
      }

      final fieldContent =
          lines.sublist(contentStart).join('\r\n').trim();
      final disposition = headers['content-disposition'];
      if (disposition == null) continue;

      // Skip file parts here — binary data is corrupted by UTF-8 decoding.
      if (disposition.contains('filename=')) continue;

      final name = disposition
          .split(';')
          .map((s) => s.trim())
          .firstWhere((s) => s.startsWith('name='), orElse: () => '')
          .substring(5)
          .replaceAll('"', '');

      if (name.isNotEmpty) {
        formData[name] = fieldContent;
      }
    }

    return formData;
  }
}
