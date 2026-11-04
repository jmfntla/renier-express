import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/utils/error_messages.dart';

const _fallback = 'Something went wrong. Please try again.';

class _FailingHttpClient implements HttpClient {
  _FailingHttpClient(this.error);

  final DioException error;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<ApiException> _apiFailure(
  int? status, {
  Map<String, dynamic>? payload,
  String? detail = 'Transport detail',
}) async {
  final options = RequestOptions(path: 'https://example.invalid/test');
  final error = DioException(
    requestOptions: options,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      data: payload,
    ),
    type: DioExceptionType.badResponse,
    message: detail,
  );
  return HttpOverrides.runZoned(() async {
    try {
      await ApiClient().get('/test');
    } on ApiException catch (error) {
      return error;
    }
    throw StateError('Expected ApiException');
  }, createHttpClient: (_) => _FailingHttpClient(error));
}

void main() {
  group('ApiClient error fallbacks', () {
    setUp(() {
      dotenv.loadFromString(envString: 'API_BASE_URL=https://example.invalid');
    });

    tearDown(dotenv.clean);

    const messages = <int?, String>{
      404:
          "We couldn't find that. It may have been removed. Go back and refresh.",
      408: 'The server is busy. Please try again in a moment.',
      429: 'The server is busy. Please try again in a moment.',
      500: 'Something went wrong on our side. Please try again in a moment.',
      503: 'Something went wrong on our side. Please try again in a moment.',
      400: _fallback,
      422: _fallback,
      null: _fallback,
    };

    for (final entry in messages.entries) {
      test('missing backend message with status ${entry.key}', () async {
        final error = await _apiFailure(entry.key);
        expect(error.userMessage, entry.value);
        expect(friendlyError(error, devMode: false), entry.value);
        expect(error.statusCode, entry.key);
        expect(
          error.developerMessage,
          entry.key == null
              ? 'Transport detail'
              : 'HTTP ${entry.key}: Transport detail',
        );
        expect(friendlyError(error, devMode: true), error.developerMessage);
      });
    }

    test('401 and 403 retain their existing messages and details', () async {
      for (final entry in const {
        401: 'Invalid email or password.',
        403: 'Your account cannot access this action yet.',
      }.entries) {
        final error = await _apiFailure(entry.key);
        expect(error.userMessage, entry.value);
        expect(error.developerMessage, 'Transport detail');
      }
    });

    test('backend messages and developer details are preserved', () async {
      for (final status in [401, 403, 404, 408, 429, 500, 422, null]) {
        final error = await _apiFailure(
          status,
          payload: {
            'message': 'Selected delivery date is at capacity',
            'error': {'developerMessage': 'Backend detail'},
          },
        );
        expect(error.userMessage, 'Selected delivery date is at capacity');
        expect(error.developerMessage, 'Backend detail');
      }
    });

    test(
      'status prefixes the backend detail when its message is absent',
      () async {
        final error = await _apiFailure(
          500,
          payload: {
            'error': {'developerMessage': 'Backend detail'},
          },
        );
        expect(error.developerMessage, 'HTTP 500: Backend detail');
      },
    );

    test(
      'status alone is retained when there is no developer detail',
      () async {
        final error = await _apiFailure(404, detail: null);
        expect(error.developerMessage, 'HTTP 404');
      },
    );
  });

  group('friendlyError', () {
    test('keeps the deliberate text of a StateError or ArgumentError', () {
      expect(
        friendlyError(
          StateError('Your session has expired. Please sign in again.'),
          devMode: false,
        ),
        'Your session has expired. Please sign in again.',
      );
      expect(
        friendlyError(
          ArgumentError('Could not start the ID photo upload. Try again.'),
          devMode: false,
        ),
        'Could not start the ID photo upload. Try again.',
      );
    });

    const leaks = [
      'RangeError: x',
      'FormatException: x',
      'NoSuchMethod: x',
      'Unhandled exception: x',
      "Instance of 'InternalError'",
      'Request failed (500).',
      'postgres query failed',
    ];

    for (final text in leaks) {
      test('hides technical text: $text', () {
        expect(friendlyError(text, devMode: false), _fallback);
        expect(
          friendlyError(text, devMode: false, fallback: 'Please try again.'),
          'Please try again.',
        );
        expect(friendlyError(ApiException(text), devMode: false), _fallback);
        expect(
          friendlyError(
            ApiException(text),
            devMode: false,
            fallback: 'Please try again.',
          ),
          'Please try again.',
        );
        expect(
          friendlyError(text, devMode: true),
          text == 'FormatException: x' ? 'x' : text,
        );
        expect(friendlyError(ApiException(text), devMode: true), text);
      });
    }

    test('a thrown StateError shows its message without the prefix', () {
      expect(friendlyError(StateError('x'), devMode: false), 'x');
      expect(friendlyError(StateError('x'), devMode: true), 'Bad state: x');
    });

    test('a FormatException is filtered before its name is stripped', () {
      expect(
        friendlyError(const FormatException('x'), devMode: false),
        _fallback,
      );
      expect(friendlyError(const FormatException('x'), devMode: true), 'x');
    });

    test('normal business messages pass through unchanged', () {
      const message = 'Selected delivery date is at capacity';
      expect(friendlyError(message, devMode: false), message);
      expect(friendlyError(Exception(message), devMode: false), message);
      expect(
        friendlyError(const ApiException(message), devMode: false),
        message,
      );
    });

    test('developer mode retains the most technical available detail', () {
      const error = ApiException(
        'postgres query failed',
        developerMessage: 'postgres stack trace',
      );
      expect(friendlyError(error, devMode: true), 'postgres stack trace');
      expect(friendlyError(error, devMode: false), _fallback);
      expect(
        friendlyError(Exception('Bad state: x'), devMode: true),
        'Bad state: x',
      );
      expect(friendlyError(TimeoutException('slow'), devMode: true), 'slow');
    });

    test('empty messages and timeouts keep their existing fallbacks', () {
      expect(friendlyError(null, devMode: false), _fallback);
      expect(friendlyError('', devMode: true), _fallback);
      expect(friendlyError(const ApiException(' '), devMode: false), _fallback);
      expect(
        friendlyError(TimeoutException('slow'), devMode: false),
        'This is taking longer than expected. Please try again.',
      );
    });
  });
}
