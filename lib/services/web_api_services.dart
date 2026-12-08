import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'package:cooli/models/app_error_model.dart';
import 'package:cooli/providers/_mixins.dart';
import 'package:cooli/utils/extensions.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '_mixins_api.dart';

/// Global Pretty API Logger Interceptor for all network requests (prints & logs)
class CooliApiLoggerInterceptor extends Interceptor {
  static const String _logName = 'API';
  static const String _startTimeKey = '_cooliRequestStartTime';
  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  void _emit(String message, {Object? error, int level = 800}) {
    debugPrint(message, wrapWidth: 1024);
    log(message, name: _logName, error: error, level: level);
  }

  String _formatPayload(dynamic data) {
    if (data == null) return 'null';
    if (data is FormData) {
      final fields = Map.fromEntries(data.fields);
      final files = data.files
          .map((e) => '${e.key}: ${e.value.filename ?? 'file'}')
          .toList();
      return 'FormData(fields: $fields, files: $files)';
    }
    if (data is Map || data is List) {
      try {
        return _prettyJson.convert(data);
      } catch (_) {
        return data.toString();
      }
    }
    return data.toString();
  }

  String _elapsedDuration(RequestOptions options) {
    final startTime = options.extra[_startTimeKey];
    if (startTime is DateTime) {
      return '${DateTime.now().difference(startTime).inMilliseconds}ms';
    }
    return 'N/A';
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startTimeKey] = DateTime.now();

    final buffer = StringBuffer()
      ..writeln('╔════════════════════════════════════════════════════════════════════════════════')
      ..writeln('║ 🚀 [API REQUEST] ${options.method.toUpperCase()} ${options.uri}')
      ..writeln('║ 📋 Headers: ${_formatPayload(options.headers)}');
    if (options.queryParameters.isNotEmpty) {
      buffer.writeln('║ 🔍 Query Parameters: ${_formatPayload(options.queryParameters)}');
    }
    if (options.data != null) {
      buffer.writeln('║ 📦 Request Body: ${_formatPayload(options.data)}');
    }
    buffer.write('╚════════════════════════════════════════════════════════════════════════════════');

    _emit(buffer.toString());

    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final duration = _elapsedDuration(response.requestOptions);
    final uriStr = response.requestOptions.uri.toString();
    final methodStr = response.requestOptions.method.toUpperCase();
    bool hasPayloadError = false;
    String? payloadErrorDetail;

    if (response.data is Map) {
      final map = response.data as Map;
      final errField = map['error'] ??
          map['errors'] ??
          map['partner_error'] ??
          map['sync_error'] ??
          map['detail'];
      if (errField != null || map['success'] == false) {
        hasPayloadError = true;
        payloadErrorDetail = errField?.toString() ?? map['message']?.toString();
      } else if (methodStr == 'POST' &&
          uriStr.endsWith('/transport/loads/') &&
          (map['message']?.toString().trim().toLowerCase() !=
              'load posted successfully')) {
        hasPayloadError = true;
        payloadErrorDetail =
            'Expected message "Load posted successfully", got "${map['message']}"';
      }
    }

    final buffer = StringBuffer()
      ..writeln('╔════════════════════════════════════════════════════════════════════════════════');
    if (hasPayloadError) {
      buffer
        ..writeln('║ ❌ [API PAYLOAD ERROR - ${response.statusCode}] $methodStr $uriStr')
        ..writeln('║ ⏱️ Elapsed Time: $duration');
      if (payloadErrorDetail != null) {
        buffer.writeln('║ ⚠️ Payload Error: $payloadErrorDetail');
      }
    } else {
      buffer
        ..writeln('║ ✅ [API RESPONSE - ${response.statusCode} ${response.statusMessage ?? 'OK'}] $methodStr $uriStr')
        ..writeln('║ ⏱️ Elapsed Time: $duration');
    }
    buffer
      ..writeln('║ 📥 Response Body: ${_formatPayload(response.data)}')
      ..write('╚════════════════════════════════════════════════════════════════════════════════');

    _emit(
      buffer.toString(),
      level: hasPayloadError ? 900 : 800,
    );

    super.onResponse(response, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final duration = _elapsedDuration(err.requestOptions);

    final buffer = StringBuffer()
      ..writeln('╔════════════════════════════════════════════════════════════════════════════════')
      ..writeln('║ ❌ [API ERROR - ${err.response?.statusCode ?? 'NO_STATUS'}] ${err.requestOptions.method.toUpperCase()} ${err.requestOptions.uri}')
      ..writeln('║ ⏱️ Elapsed Time: $duration')
      ..writeln('║ ⚠️ Error Type: ${err.type}')
      ..writeln('║ ⚠️ Error Message: ${err.message}');
    if (err.response?.data != null) {
      buffer.writeln('║ 📥 Error Response: ${_formatPayload(err.response?.data)}');
    }
    buffer.write('╚════════════════════════════════════════════════════════════════════════════════');

    _emit(
      buffer.toString(),
      error: err,
      level: 1000,
    );

    super.onError(err, handler);
  }
}

class WebAPIService with WebAPIMixin, MixinAPIProvider {
  static final WebAPIService _instance = WebAPIService._initialise();
  factory WebAPIService() => _instance;

  WebAPIService._initialise()
      : _dio = Dio(BaseOptions(
            headers: {
              "accept": "application/json",
            })) {
    _dio.interceptors.add(CooliApiLoggerInterceptor());
  }

  final Dio _dio;

  Dio get dio => _dio;

  Future<bool> initTokenToHeader({bool initToken = true}) async {
    final token = await getTokenFromSharedPref();
    if (token == null || token.trim().isEmpty) {
      _dio.options.headers.remove('Authorization');
      return true;
    }
    _dio.options.headers.remove('Authorization');
    if (initToken) {
      final clean = token.trim();
      final authHeader = clean.startsWith('Bearer ') || clean.startsWith('Token ')
          ? clean
          : 'Bearer $clean';
      _dio.options.headers['Authorization'] = authHeader;
      log('🔑 [WebAPIService] Authorization Header set ==> $authHeader', name: 'WebAPIService');
    }
    return true;
  }

  /// Manually set the Authorization token on the active Dio client
  void setToken(String token) {
    final clean = token.trim();
    if (clean.isEmpty) {
      clearToken();
      return;
    }
    final authHeader = clean.startsWith('Bearer ') || clean.startsWith('Token ')
        ? clean
        : 'Bearer $clean';
    _dio.options.headers['Authorization'] = authHeader;
    log('🔑 [WebAPIService] Explicit Authorization Header set ==> $authHeader', name: 'WebAPIService');
  }

  /// Manually remove the Authorization token from the Dio client
  void clearToken() {
    _dio.options.headers.remove('Authorization');
    log('🔒 [WebAPIService] Authorization Header cleared', name: 'WebAPIService');
  }

  ///initialize language code in header
  Future<bool> initLangPrefToHeader() =>
      getLanguageSharedPref().then((languageCode) async {
        if (_dio.options.headers.containsKey('lang')) {
          _dio.options.headers.remove('lang');
        }
        _dio.options.headers.putIfAbsent('lang', () => languageCode ?? 'en');
        return true;
      });

  /// Initializes the tenant code in the header.
  Future<bool> initTenantPrefToHeader() =>
      getTenantCodeSharedPref().then((tenantCode) async {
        if (_dio.options.headers.containsKey('tenant')) {
          _dio.options.headers.remove('tenant');
        }
        _dio.options.headers.putIfAbsent('tenant', () => tenantCode ?? '0');
        return true;
      });

  /// Executes an API call and handles its response.
  Future<T> executeAPI<T>({
    required Future<Response<dynamic>> methodToCall,
    required FutureOr<T> Function(
      Map<dynamic, dynamic> value,
    ) converter,
    Function(AppError msg)? onError,
    Function(T value)? onSuccess,
    Function? functionToRefresh,
  }) {
    return methodToCall
        .then(validateResStatusData)
        .then(converter)
        .then((value) {
      onSuccess?.call(value);
      return value;
    }).catchError((ex) {
      onDioError(ex, 'setRegistrationVerifyOTP',
          apiFunction: functionToRefresh);
      throw ex;
    }, test: (ex) => ex is DioException).handleAPIException(
      handleAPIException: handleAPIException,
      onShowError: (msg) {
        onError?.call(msg);
      },
    );
  }
}
