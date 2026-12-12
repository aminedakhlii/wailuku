import 'dart:io';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

/// Utilities for handling file uploads and downloads.
class FileUtils {
  /// Max upload size in bytes (default 10 MiB).
  static const int defaultMaxFileBytes = 10 << 20;

  /// Extracts the first file from a multipart form-data request.
  ///
  /// Returns a map with: `filename`, `contentType`, `bytes`, `size`.
  static Future<Map<String, dynamic>> extractFile(
    HttpRequest request, {
    int maxFileBytes = defaultMaxFileBytes,
  }) async {
    final contentType = request.headers.contentType;
    if (contentType == null ||
        !contentType.mimeType.contains('multipart/form-data')) {
      throw const FormatException('Request is not multipart/form-data');
    }

    final boundary = contentType.parameters['boundary'];
    if (boundary == null) {
      throw const FormatException('No boundary found in Content-Type header');
    }

    final transformer = MimeMultipartTransformer(boundary);
    final parts = await transformer.bind(request).toList();

    for (final part in parts) {
      final contentDisposition = part.headers['content-disposition'];
      if (contentDisposition == null) continue;

      final filename = _extractFilename(contentDisposition);
      if (filename == null || filename.isEmpty) continue;

      final safeName = sanitizeFilename(filename);
      final bytes = await _readLimited(part, maxFileBytes);
      final partContentType = part.headers['content-type'];

      return {
        'filename': safeName,
        'contentType': partContentType ??
            lookupMimeType(safeName) ??
            'application/octet-stream',
        'bytes': bytes,
        'size': bytes.length,
      };
    }

    throw const FormatException('No file found in request');
  }

  /// Saves an uploaded file under [directory] using a sanitized basename.
  ///
  /// Rejects path traversal attempts in the filename.
  static Future<String> saveFile(
    Map<String, dynamic> fileData,
    String directory, {
    String? filename,
  }) async {
    final dir = Directory(directory);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final rawName = filename ?? fileData['filename'] as String;
    final safeName = sanitizeFilename(rawName);
    final resolvedDir = await dir.resolveSymbolicLinks();
    final filePath = p.join(resolvedDir, safeName);
    final normalized = p.normalize(filePath);

    if (!p.isWithin(resolvedDir, normalized) && normalized != resolvedDir) {
      throw ArgumentError('Invalid filename: path traversal detected');
    }

    final file = File(normalized);
    await file.writeAsBytes(fileData['bytes'] as List<int>);
    return file.path;
  }

  /// Strips directories and dangerous characters from a user-supplied name.
  static String sanitizeFilename(String filename) {
    var name = p.basename(filename.replaceAll('\\', '/'));
    name = name.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    if (name.isEmpty || name == '.' || name == '..') {
      throw ArgumentError('Invalid filename');
    }
    return name;
  }

  static String? _extractFilename(String contentDisposition) {
    final starred =
        RegExp(r"filename\*=(?:UTF-8''|utf-8'')([^;]+)").firstMatch(contentDisposition);
    if (starred != null) {
      return Uri.decodeComponent(starred.group(1)!.trim());
    }
    final quoted =
        RegExp(r'filename="([^"]*)"').firstMatch(contentDisposition);
    if (quoted != null) return quoted.group(1);
    final plain =
        RegExp(r'filename=([^;]+)').firstMatch(contentDisposition);
    return plain?.group(1)?.trim();
  }

  static Future<List<int>> _readLimited(
    Stream<List<int>> stream,
    int maxBytes,
  ) async {
    final result = <int>[];
    await for (final chunk in stream) {
      if (result.length + chunk.length > maxBytes) {
        throw StateError('File exceeds maximum size of $maxBytes bytes');
      }
      result.addAll(chunk);
    }
    return result;
  }
}
