import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/runtime_env.dart';
import '../utils/api_exception.dart';
import '../utils/simulated_clock.dart';

class ApiClient {
  ApiClient()
    : _baseUrls = _resolveBaseUrls(),
      _dio = Dio(
        BaseOptions(
          // 10s, not 3s: the backend is a remote Railway service now, so a
          // connect can involve TLS setup over mobile data and a cold start.
          connectTimeout: const Duration(seconds: 10),
          sendTimeout: const Duration(seconds: 25),
          receiveTimeout: const Duration(seconds: 20),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );

  final Dio _dio;
  final List<String> _baseUrls;

  /// Resolves the single backend URL. Kept as a list so [_send]'s retry loop and
  /// [ApiException.attemptedUrls] keep working unchanged, but there is only ever
  /// one entry: the deployed backend from `API_BASE_URL`.
  static List<String> _resolveBaseUrls() {
    final configured = RuntimeEnv.apiBaseUrl?.trim();
    if (configured == null || configured.isEmpty) {
      throw StateError(
        'API_BASE_URL is not set. Provide it via --dart-define=API_BASE_URL=... '
        'or in mobile/.env (see mobile/.env.example). The app no longer falls '
        'back to localhost or a LAN address.',
      );
    }
    return [configured.replaceFirst(RegExp(r'/$'), '')];
  }

  Future<dynamic> get(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) {
    return _send(
      'GET',
      path,
      accessToken: accessToken,
      request: (url, options) => _dio.get<dynamic>(
        url,
        queryParameters: queryParameters,
        options: options,
      ),
    );
  }

  Future<String> getText(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) async {
    final result = await _send(
      'GET',
      path,
      accessToken: accessToken,
      request: (url, options) => _dio.get<String>(
        url,
        queryParameters: queryParameters,
        options: Options(
          headers: options.headers,
          responseType: ResponseType.plain,
        ),
      ),
    );
    return result as String;
  }

  Future<dynamic> post(
    String path, {
    Object? data,
    String? accessToken,
    Duration? receiveTimeout,
  }) {
    return _send(
      'POST',
      path,
      accessToken: accessToken,
      receiveTimeout: receiveTimeout,
      request: (url, options) =>
          _dio.post<dynamic>(url, data: data, options: options),
    );
  }

  Future<dynamic> postMultipart(
    String path, {
    required Map<String, dynamic> fields,
    required MultipartFile Function() file,
    required String accessToken,
    Map<String, String>? extraHeaders,
  }) {
    return _send(
      'POST',
      path,
      accessToken: accessToken,
      contentType: Headers.multipartFormDataContentType,
      extraHeaders: extraHeaders,
      request: (url, options) {
        final formData = FormData.fromMap({...fields, 'file': file()});
        return _dio.post<dynamic>(url, data: formData, options: options);
      },
    );
  }

  Future<dynamic> patch(String path, {Object? data, String? accessToken}) {
    return _send(
      'PATCH',
      path,
      accessToken: accessToken,
      request: (url, options) =>
          _dio.patch<dynamic>(url, data: data, options: options),
    );
  }

  Future<dynamic> put(String path, {Object? data, String? accessToken}) {
    return _send(
      'PUT',
      path,
      accessToken: accessToken,
      request: (url, options) =>
          _dio.put<dynamic>(url, data: data, options: options),
    );
  }

  Future<dynamic> delete(String path, {Object? data, String? accessToken}) {
    return _send(
      'DELETE',
      path,
      accessToken: accessToken,
      request: (url, options) =>
          _dio.delete<dynamic>(url, data: data, options: options),
    );
  }

  Future<dynamic> _send(
    String method,
    String path, {
    required Future<Response<dynamic>> Function(String url, Options options)
    request,
    String? accessToken,
    String? contentType,
    Duration? receiveTimeout,
    Map<String, String>? extraHeaders,
  }) async {
    DioException? lastConnectivityError;

    for (final baseUrl in _baseUrls) {
      final url = _composeUrl(baseUrl, path);
      final stopwatch = Stopwatch()..start();
      try {
        final response = await request(
          url,
          _options(
            accessToken,
            contentType: contentType,
            receiveTimeout: receiveTimeout,
            extraHeaders: extraHeaders,
          ),
        );
        stopwatch.stop();
        _adoptSimulatedClock(response.headers);
        _logApi(
          '$method $path -> ${response.statusCode ?? 200} in ${stopwatch.elapsedMilliseconds}ms via $baseUrl',
        );
        return _unwrap(response.data);
      } on DioException catch (error) {
        stopwatch.stop();
        // A 4xx carries the header too, and a session that is mostly rejected
        // requests should still follow the simulated clock.
        if (error.response != null) {
          _adoptSimulatedClock(error.response!.headers);
        }
        if (_isConnectivityIssue(error)) {
          _logApi(
            '$method $path connectivity issue after ${stopwatch.elapsedMilliseconds}ms via $baseUrl: ${error.message ?? error.type.name}',
          );
          lastConnectivityError = error;
          continue;
        }
        final apiError = _describeError(error);
        _logApi(
          '$method $path failed in ${stopwatch.elapsedMilliseconds}ms via $baseUrl: ${apiError.developerMessage ?? apiError.userMessage}',
        );
        throw apiError;
      }
    }

    throw _describeConnectivityFailure(
      lastConnectivityError,
      attemptedUrls: _baseUrls,
    );
  }

  /// Business-time drift, in milliseconds, as the backend reports it.
  ///
  /// Only sent while the backend has `SIMULATION_ENABLED=true`; see
  /// [SimulatedClock]. Read off every response, so a clock moved in the
  /// control panel reaches the app on its next poll instead of needing a
  /// restart. Mirrors `SIMULATED_CLOCK_HEADER` in
  /// `backend/src/common/simulation-request.middleware.ts`.
  static const String simulatedClockHeader = 'x-simulated-clock-offset-ms';

  void _adoptSimulatedClock(Headers headers) {
    SimulatedClock.adoptFromHeader(headers.value(simulatedClockHeader));
  }

  Options _options(
    String? accessToken, {
    String? contentType,
    Duration? receiveTimeout,
    Map<String, String>? extraHeaders,
  }) {
    final headers = <String, dynamic>{};
    if (extraHeaders != null) {
      headers.addAll(extraHeaders);
    }
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }
    final testRunId = RuntimeEnv.testRunId;
    if (testRunId != null && testRunId.isNotEmpty) {
      headers['X-Test-Run-Id'] = testRunId;
    }

    return Options(
      headers: headers,
      contentType: contentType,
      receiveTimeout: receiveTimeout,
    );
  }

  String _composeUrl(String baseUrl, String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return path;
    }
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return '$baseUrl$normalizedPath';
  }

  bool _isConnectivityIssue(DioException error) {
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout;
  }

  ApiException _describeError(DioException error) {
    final statusCode = error.response?.statusCode;
    final payload = error.response?.data;

    String? userMessage;
    String? developerMessage;

    if (payload is Map<String, dynamic>) {
      userMessage = _extractMessage(payload['message']);
      final nestedError = payload['error'];
      if (nestedError is Map<String, dynamic>) {
        userMessage ??= _extractMessage(nestedError['message']);
        developerMessage = _extractMessage(nestedError['developerMessage']);
      } else if (nestedError is String && nestedError.trim().isNotEmpty) {
        userMessage ??= nestedError.trim();
      }
    }

    if (userMessage == null) {
      if (statusCode == 401) {
        userMessage = 'Invalid email or password.';
      } else if (statusCode == 403) {
        userMessage = 'Your account cannot access this action yet.';
      } else {
        if (statusCode == 404) {
          userMessage =
              "We couldn't find that. It may have been removed. Go back and refresh.";
        } else if (statusCode == 408 || statusCode == 429) {
          userMessage = 'The server is busy. Please try again in a moment.';
        } else if (statusCode != null && statusCode >= 500) {
          userMessage =
              'Something went wrong on our side. Please try again in a moment.';
        } else {
          userMessage = 'Something went wrong. Please try again.';
        }
        if (statusCode != null) {
          final detail = developerMessage ??
              (error.message?.trim().isNotEmpty == true
                  ? error.message!.trim()
                  : null);
          developerMessage =
              'HTTP $statusCode${detail == null ? '' : ': $detail'}';
        }
      }
    }

    // Fall back to Dio's own detail for developer mode when the backend did not
    // provide a separate technical message.
    developerMessage ??= error.message?.trim().isNotEmpty == true
        ? error.message!.trim()
        : null;

    return ApiException(
      userMessage,
      developerMessage: developerMessage,
      statusCode: statusCode,
    );
  }

  String? _extractMessage(dynamic value) {
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
    if (value is List && value.isNotEmpty) {
      return value.join(', ');
    }
    return null;
  }

  /// User-facing copy for a connectivity failure, split by what actually
  /// happened.
  ///
  /// A timeout is not a failed connection: the request reached the network and
  /// the server did not answer inside the 10s connect / 25s send / 20s receive
  /// budget, which a cold-starting Railway service does on its own. Telling a
  /// member on a healthy connection to check their internet is wrong, so only
  /// a genuine [DioExceptionType.connectionError] — or an unknown cause —
  /// keeps the connectivity wording.
  @visibleForTesting
  static String connectivityUserMessage(DioExceptionType? type) {
    switch (type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'The server took too long to respond. It may still be waking '
            'up, so please try again in a moment.';
      default:
        return "Can't reach the server. Please check your internet connection "
            'and try again.';
    }
  }

  ApiException _describeConnectivityFailure(
    DioException? error, {
    required List<String> attemptedUrls,
  }) {
    final developerDetails = [
      'Unable to reach the backend server.',
      'Tried: ${attemptedUrls.join(', ')}.',
      'Make sure the Nest API is running on port 3000 and that your device can reach your computer on the selected host.',
    ];

    if (error != null) {
      developerDetails.add('DioExceptionType: ${error.type.name}.');
      if (error.message != null && error.message!.trim().isNotEmpty) {
        developerDetails.add(error.message!.trim());
      }
    }

    return ApiException(
      connectivityUserMessage(error?.type),
      developerMessage: developerDetails.join(' '),
    );
  }

  dynamic _unwrap(dynamic payload) {
    if (payload is Map<String, dynamic> && payload.containsKey('data')) {
      return payload['data'];
    }
    return payload;
  }

  void _logApi(String message) {
    if (!kDebugMode) {
      return;
    }
    debugPrint('[API] $message');
  }
}
