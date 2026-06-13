import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/runtime_env.dart';

class ApiClient {
  ApiClient()
    : _baseUrls = _resolveBaseUrls(),
      _dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 3),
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

  static List<String> _resolveBaseUrls() {
    String? normalized(String? value) => value == null || value.isEmpty
        ? null
        : value.replaceFirst(RegExp(r'/$'), '');

    final urls = <String>[
      if (normalized(RuntimeEnv.apiBaseUrl) case final String baseUrl) baseUrl,
      if (normalized(RuntimeEnv.apiLanBaseUrl) case final String baseUrl)
        baseUrl,
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
        normalized(RuntimeEnv.apiAndroidEmulatorBaseUrl) ??
            'http://10.0.2.2:3000',
      if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) ...const [
        'http://127.0.0.1:3000',
        'http://localhost:3000',
      ],
      if (kIsWeb) 'http://localhost:3000',
    ];

    return urls.toSet().toList(growable: false);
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
  }) {
    return _send(
      'POST',
      path,
      accessToken: accessToken,
      contentType: Headers.multipartFormDataContentType,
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
          ),
        );
        stopwatch.stop();
        _logApi(
          '$method $path -> ${response.statusCode ?? 200} in ${stopwatch.elapsedMilliseconds}ms via $baseUrl',
        );
        return _unwrap(response.data);
      } on DioException catch (error) {
        stopwatch.stop();
        if (_isConnectivityIssue(error)) {
          _logApi(
            '$method $path connectivity issue after ${stopwatch.elapsedMilliseconds}ms via $baseUrl: ${error.message ?? error.type.name}',
          );
          lastConnectivityError = error;
          continue;
        }
        _logApi(
          '$method $path failed in ${stopwatch.elapsedMilliseconds}ms via $baseUrl: ${_describeError(error)}',
        );
        throw Exception(_describeError(error));
      }
    }

    throw Exception(
      _describeConnectivityFailure(
        lastConnectivityError,
        attemptedUrls: _baseUrls,
      ),
    );
  }

  Options _options(
    String? accessToken, {
    String? contentType,
    Duration? receiveTimeout,
  }) {
    final headers = <String, dynamic>{};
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

  String _describeError(DioException error) {
    final statusCode = error.response?.statusCode;
    final payload = error.response?.data;

    if (payload is Map<String, dynamic>) {
      final message = payload['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
      if (message is List && message.isNotEmpty) {
        return message.join(', ');
      }
      final nestedError = payload['error'];
      if (nestedError is Map<String, dynamic>) {
        final nestedMessage = nestedError['message'];
        if (nestedMessage is String && nestedMessage.trim().isNotEmpty) {
          return nestedMessage;
        }
        if (nestedMessage is List && nestedMessage.isNotEmpty) {
          return nestedMessage.join(', ');
        }
      }
      if (nestedError is String && nestedError.trim().isNotEmpty) {
        return nestedError;
      }
    }

    if (statusCode == 401) {
      return 'Invalid email or password.';
    }
    if (statusCode == 403) {
      return 'Your account cannot access this action yet.';
    }

    return 'Request failed${statusCode == null ? '' : ' ($statusCode)'}.';
  }

  String _describeConnectivityFailure(
    DioException? error, {
    required List<String> attemptedUrls,
  }) {
    final details = [
      'Unable to reach the backend server.',
      'Tried: ${attemptedUrls.join(', ')}.',
      'Make sure the Nest API is running on port 3000 and that your device can reach your computer on the selected host.',
    ];

    if (error != null &&
        error.message != null &&
        error.message!.trim().isNotEmpty) {
      details.add(error.message!.trim());
    }

    return details.join(' ');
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
