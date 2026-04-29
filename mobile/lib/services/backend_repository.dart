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

  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId,
  ) async {
    final response =
        await _apiClient.get('/bookings/$bookingId', accessToken: accessToken)
            as Map<String, dynamic>;

    return BookingDetail.fromJson(response);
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

  Future<void> cancelBooking(String accessToken, String bookingId) async {
    await _apiClient.patch(
      '/bookings/$bookingId/cancel',
      accessToken: accessToken,
    );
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

  Future<List<NotificationItem>> notifications(String accessToken) async {
    final response =
        await _apiClient.get('/notifications', accessToken: accessToken)
            as List<dynamic>;

    return response
        .map((item) => NotificationItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> markNotificationRead(
    String accessToken,
    String notificationId,
  ) async {
    await _apiClient.patch(
      '/notifications/$notificationId/read',
      accessToken: accessToken,
    );
  }

  Future<AdminDashboardSummary> adminDashboard(String accessToken) async {
    final response =
        await _apiClient.get(
              '/admin/analytics/dashboard',
              accessToken: accessToken,
            )
            as Map<String, dynamic>;

    return AdminDashboardSummary.fromJson(response);
  }

  Future<AiStatusSummary> aiStatus(String accessToken) async {
    final response =
        await _apiClient.get('/admin/ai/status', accessToken: accessToken)
            as Map<String, dynamic>;

    return AiStatusSummary.fromJson(response);
  }

  Future<CapacitySummary> capacity(String accessToken, DateTime date) async {
    final response =
        await _apiClient.get(
              '/ai/capacity/${date.toIso8601String().split('T').first}',
              accessToken: accessToken,
            )
            as Map<String, dynamic>;

    return CapacitySummary.fromJson(response);
  }

  Future<void> updateOrderStatus(
    String accessToken,
    String orderId, {
    required String toStatus,
    String? remarks,
  }) async {
    await _apiClient.patch(
      '/orders/$orderId/status',
      accessToken: accessToken,
      data: {
        'toStatus': toStatus,
        if (remarks != null && remarks.trim().isNotEmpty)
          'remarks': remarks.trim(),
      },
    );
  }

  Future<void> submitPod(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    required String signaturePath,
    required String paymentStatus,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {
    final data = <String, dynamic>{
      'stopId': stopId,
      'photoPath': photoPath,
      'signaturePath': signaturePath,
      'paymentStatus': paymentStatus,
      if (remarks != null && remarks.trim().isNotEmpty)
        'remarks': remarks.trim(),
    };
    if (latitude != null) {
      data['latitude'] = latitude;
    }
    if (longitude != null) {
      data['longitude'] = longitude;
    }

    await _apiClient.post(
      '/orders/$orderId/pod',
      accessToken: accessToken,
      data: data,
    );
  }
}
