import 'package:dio/dio.dart';

const String kServerIssueMessage = 'Server issue';

/// Returns true when [text] appears to contain raw HTML error markup.
bool isHtmlErrorResponse(String text) {
  final lower = text.toLowerCase();
  return lower.contains('<!doctype') ||
      lower.contains('<html') ||
      lower.contains('<head') ||
      lower.contains('<body') ||
      lower.contains('<title') ||
      lower.contains('<h1>') ||
      lower.contains('</div>') ||
      lower.contains('</p>');
}

/// Returns true when HTTP status code is in the 400–599 client/server error range.
bool isHttpErrorStatus(int? statusCode) {
  return statusCode != null && statusCode >= 400 && statusCode <= 599;
}

/// Replaces HTML responses (or empty 400–599 bodies) with `'Server issue'`.
String sanitizeErrorMessage(
  String raw, {
  int? statusCode,
  String fallback = kServerIssueMessage,
}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return isHttpErrorStatus(statusCode) ? kServerIssueMessage : fallback;
  }
  if (isHtmlErrorResponse(trimmed)) {
    return kServerIssueMessage;
  }
  return trimmed;
}

/// Extracts a user-safe error message from a [DioException] or generic error.
///
/// - If the response body is HTML or a non-JSON 400–599 error, returns `'Server issue'`.
/// - If the response body is a JSON Map with readable validation errors, preserves them
///   (still filtering out any HTML fragments).
String formatApiError(
  Object error, {
  required String fallback,
}) {
  if (error is DioException) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;

    if (data is Map) {
      final direct = data['error'] ?? data['detail'] ?? data['message'];
      if (direct is String && direct.trim().isNotEmpty) {
        return sanitizeErrorMessage(
          direct,
          statusCode: statusCode,
          fallback: kServerIssueMessage,
        );
      }
      final parts = <String>[];
      data.forEach((key, value) {
        if (value is List && value.isNotEmpty) {
          final joined = value.join(', ');
          if (!isHtmlErrorResponse(joined)) {
            parts.add('$key: $joined');
          }
        } else if (value is String &&
            value.trim().isNotEmpty &&
            !isHtmlErrorResponse(value)) {
          parts.add('$key: ${value.trim()}');
        }
      });
      if (parts.isNotEmpty) return parts.join('\n');
      if (isHttpErrorStatus(statusCode)) return kServerIssueMessage;
    } else if (data is String) {
      if (isHtmlErrorResponse(data) || isHttpErrorStatus(statusCode)) {
        return kServerIssueMessage;
      }
      final trimmed = data.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }

    if (isHttpErrorStatus(statusCode)) {
      return kServerIssueMessage;
    }
    if (error.message != null && error.message!.trim().isNotEmpty) {
      return sanitizeErrorMessage(error.message!, fallback: fallback);
    }
  }
  final str = error.toString();
  if (isHtmlErrorResponse(str)) return kServerIssueMessage;
  return fallback;
}
