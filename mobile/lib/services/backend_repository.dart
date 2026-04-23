import '../models/app_models.dart';
import 'api_client.dart';

class BackendRepository {
  BackendRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<SessionUser> login(String email, String password) async {
    final response =
        await _apiClient.post(
              '/auth/login',
              data: {'email': email.trim(), 'password': password},
            )
            as Map<String, dynamic>;

    return SessionUser.fromProfileJson(
      response['profile'] as Map<String, dynamic>,
      accessToken: response['accessToken'] as String?,
    );
  }

  Future<SessionUser> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
  }) async {
    final response =
        await _apiClient.post(
              '/auth/register',
              data: {
                'fullName': fullName.trim(),
                'email': email.trim(),
                'contactNumber': contactNumber.trim(),
                'password': password,
              },
            )
            as Map<String, dynamic>;

    return SessionUser.fromProfileJson(
      response['profile'] as Map<String, dynamic>,
    );
  }

  Future<List<BookingSummary>> memberBookings(String accessToken) async {
    final response =
        await _apiClient.get('/bookings', accessToken: accessToken)
            as List<dynamic>;

    return response
        .map((item) => BookingSummary.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<BookingSummary> createBooking(
    String accessToken,
    CreateBookingInput input,
  ) async {
    final response =
        await _apiClient.post(
              '/bookings',
              accessToken: accessToken,
              data: input.toJson(),
            )
            as Map<String, dynamic>;

    return BookingSummary.fromJson(response);
  }

  Future<List<PendingMember>> pendingMembers(String accessToken) async {
    final response =
        await _apiClient.get('/admin/members/pending', accessToken: accessToken)
            as List<dynamic>;

    return response
        .map((item) => PendingMember.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> approveMember(String accessToken, String memberId) async {
    await _apiClient.post(
      '/admin/members/$memberId/verify',
      accessToken: accessToken,
    );
  }

  Future<List<BatchSummary>> batches(String accessToken, {String? date}) async {
    final response =
        await _apiClient.get(
              '/admin/batches',
              accessToken: accessToken,
              queryParameters: date == null ? null : {'date': date},
            )
            as List<dynamic>;

    return response
        .map((item) => BatchSummary.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<BatchSummary>> generateBatches(
    String accessToken, {
    required DateTime date,
  }) async {
    final response =
        await _apiClient.post(
              '/admin/batches/generate',
              accessToken: accessToken,
              data: {'date': date.toIso8601String()},
            )
            as Map<String, dynamic>;

    final batches = response['batches'] as List<dynamic>? ?? const [];
    return batches
        .map((item) => BatchSummary.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<RouteStop>> riderTodayRoute(String accessToken) async {
    final response =
        await _apiClient.get('/rider/route/today', accessToken: accessToken)
            as List<dynamic>;

    final routeStops = <RouteStop>[];
    for (final batch in response.cast<Map<String, dynamic>>()) {
      final batchId = batch['id'] as String? ?? '';
      final stops = batch['stops'] as List<dynamic>? ?? const [];
      routeStops.addAll(
        stops.map(
          (item) => RouteStop.fromJson(
            item as Map<String, dynamic>,
            batchId: batchId,
          ),
        ),
      );
    }

    routeStops.sort((a, b) => a.sequence.compareTo(b.sequence));
    return routeStops;
  }
}
