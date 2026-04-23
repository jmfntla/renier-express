import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiClient {
  ApiClient()
    : _dio = Dio(
        BaseOptions(
          baseUrl: _resolveBaseUrl(),
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
        ),
      );

  final Dio _dio;

  static String _resolveBaseUrl() {
    try {
      return dotenv.env['API_BASE_URL'] ?? 'http://10.0.2.2:3000';
    } catch (_) {
      return 'http://10.0.2.2:3000';
    }
  }

  Future<dynamic> get(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) async {
    final response = await _dio.get<dynamic>(
      path,
      queryParameters: queryParameters,
      options: _options(accessToken),
    );
    return _unwrap(response.data);
  }

  Future<dynamic> post(String path, {Object? data, String? accessToken}) async {
    final response = await _dio.post<dynamic>(
      path,
      data: data,
      options: _options(accessToken),
    );
    return _unwrap(response.data);
  }

  Future<dynamic> patch(
    String path, {
    Object? data,
    String? accessToken,
  }) async {
    final response = await _dio.patch<dynamic>(
      path,
      data: data,
      options: _options(accessToken),
    );
    return _unwrap(response.data);
  }

  Options _options(String? accessToken) {
    final headers = <String, dynamic>{};
    if (accessToken != null && accessToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $accessToken';
    }

    return Options(headers: headers);
  }

  dynamic _unwrap(dynamic payload) {
    if (payload is Map<String, dynamic> && payload.containsKey('data')) {
      return payload['data'];
    }
    return payload;
  }
}
