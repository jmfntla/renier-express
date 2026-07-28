/// An error from the backend that carries both a user-facing message and an
/// optional developer-facing message. [friendlyError] decides which to show
/// based on the app's developer-mode setting.
class ApiException implements Exception {
  const ApiException(
    this.userMessage, {
    this.developerMessage,
    this.statusCode,
  });

  /// Safe, friendly text intended for end users.
  final String userMessage;

  /// Raw technical detail (backend developerMessage, status codes, URLs).
  /// Only surfaced when the app is in developer mode.
  final String? developerMessage;

  final int? statusCode;

  @override
  String toString() => userMessage;
}
