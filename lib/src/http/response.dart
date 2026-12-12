import 'dart:convert';
import 'dart:io';

/// A class that provides a convenient interface for sending HTTP responses.
class Response {
  final HttpResponse _response;
  int _statusCode;
  bool _closed = false;

  /// Creates a new Response instance from an HttpResponse.
  Response(this._response) : _statusCode = HttpStatus.ok;

  /// Whether the response has already been closed.
  bool get isClosed => _closed;

  /// Get the current status code.
  int get statusCode => _statusCode;

  /// Set the status code.
  set statusCode(int code) {
    _statusCode = code;
    if (!_closed) {
      _response.statusCode = code;
    }
  }

  /// Sets the HTTP status code for the response (chainable).
  Response status(int statusCode) {
    this.statusCode = statusCode;
    return this;
  }

  /// Sets a response header.
  Response header(String name, Object value) {
    if (!_closed) {
      _response.headers.set(name, value);
    }
    return this;
  }

  /// Sends a text response and closes the connection.
  Response send(String message) {
    if (_closed) return this;
    _response.write(message);
    close();
    return this;
  }

  /// Sends a JSON response and closes the connection.
  Response json(Object jsonData) {
    if (_closed) return this;
    _response.headers.contentType = ContentType.json;
    _response.write(jsonEncode(jsonData));
    close();
    return this;
  }

  /// Closes the HTTP response connection (idempotent).
  void close() {
    if (_closed) return;
    _closed = true;
    _response.close();
  }
}
