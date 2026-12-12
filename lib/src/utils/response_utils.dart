import 'dart:io';

import '../http/response.dart';

/// Static helpers for common response shapes.
class ResponseUtils {
  /// Sends a successful text response with status 200.
  static void sendOk(Response res, String message) {
    res.status(HttpStatus.ok).send(message);
  }

  /// Sends an error response with the given status (default 500).
  static void sendError(
    Response res,
    String message, {
    int statusCode = HttpStatus.internalServerError,
  }) {
    res.status(statusCode).send(message);
  }
}
