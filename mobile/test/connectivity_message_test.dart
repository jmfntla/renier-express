import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/utils/error_messages.dart';

/// Regression test for QA F53: every connectivity failure used to render
/// "Can't reach the server. Please check your internet connection", including
/// the timeouts a cold-starting backend produces on a perfectly healthy
/// connection.

void main() {
  group('ApiClient.connectivityUserMessage', () {
    const timeoutTypes = [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ];

    test('a timeout blames the server, not the connection', () {
      for (final type in timeoutTypes) {
        final message = ApiClient.connectivityUserMessage(type);
        expect(
          message,
          contains('took too long'),
          reason: '$type should read as a slow server',
        );
        expect(message.toLowerCase(), isNot(contains('internet connection')));
      }
    });

    test('a real connection error keeps the connectivity wording', () {
      final message = ApiClient.connectivityUserMessage(
        DioExceptionType.connectionError,
      );
      expect(message, contains('check your internet connection'));
    });

    test('an unknown cause falls back to the connectivity wording', () {
      expect(
        ApiClient.connectivityUserMessage(null),
        contains('check your internet connection'),
      );
      expect(
        ApiClient.connectivityUserMessage(DioExceptionType.unknown),
        contains('check your internet connection'),
      );
    });

    test('neither message trips the technical-leak filter', () {
      for (final type in [...timeoutTypes, DioExceptionType.connectionError]) {
        final message = ApiClient.connectivityUserMessage(type);
        expect(
          friendlyError(Exception(message), devMode: false),
          message,
          reason: '$type message must survive friendlyError unchanged',
        );
      }
    });
  });
}
