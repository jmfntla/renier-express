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
      refreshToken: response['refreshToken'] as String?,
      expiresAt: response['expiresAt'] as int?,
    );
  }

  Future<SessionUser> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
    String? dcphIdPhotoPath,
  }) async {
    final response =
        await _apiClient.post(
              '/auth/register',
              data: {
                'fullName': fullName.trim(),
                'email': email.trim(),
                'contactNumber': contactNumber.trim(),
                'password': password,
                if (dcphIdPhotoPath != null && dcphIdPhotoPath.isNotEmpty)
                  'dcphIdPhotoPath': dcphIdPhotoPath,
              },
            )
            as Map<String, dynamic>;

    return SessionUser.fromProfileJson(
      response['profile'] as Map<String, dynamic>,
    );
  }

  Future<Map<String, dynamic>> generateInviteLink(String accessToken) async {
    final response =
        await _apiClient.post(
              '/admin/invites',
              accessToken: accessToken,
            )
            as Map<String, dynamic>;

    return response;
  }

  Future<void> requestPasswordReset(String email) async {
    await _apiClient.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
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

  Future<List<BookingSummary>> adminBookings(String accessToken) async {
    final response =
        await _apiClient.get('/admin/bookings', accessToken: accessToken)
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

  Future<BookingSummary> createIntradayBooking(
    String accessToken,
    CreateBookingInput input,
  ) async {
    final response =
        await _apiClient.post(
              '/bookings/intraday',
              accessToken: accessToken,
              data: input.toIntradayJson(),
            )
            as Map<String, dynamic>;

    return BookingSummary.fromJson(response['order'] as Map<String, dynamic>);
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

  Future<List<AdminMemberSummary>> adminMembers(String accessToken) async {
    final response =
        await _apiClient.get('/admin/members', accessToken: accessToken)
            as List<dynamic>;

    return response
        .map(
          (item) => AdminMemberSummary.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> approveMember(String accessToken, String memberId) async {
    await _apiClient.post(
      '/admin/members/$memberId/verify',
      accessToken: accessToken,
    );
  }

  Future<void> rejectMember(
    String accessToken,
    String memberId, {
    String? rejectionReason,
  }) async {
    await _apiClient.post(
      '/admin/members/$memberId/reject',
      accessToken: accessToken,
      data: {
        if (rejectionReason != null && rejectionReason.trim().isNotEmpty)
          'rejectionReason': rejectionReason.trim(),
      },
    );
  }

  Future<void> suspendMember(
    String accessToken,
    String memberId, {
    String? reason,
  }) async {
    await _apiClient.post(
      '/admin/members/$memberId/suspend',
      accessToken: accessToken,
      data: {
        if (reason != null && reason.trim().isNotEmpty)
          'rejectionReason': reason.trim(),
      },
    );
  }

  Future<void> reactivateMember(String accessToken, String memberId) async {
    await _apiClient.post(
      '/admin/members/$memberId/reactivate',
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

  Future<BatchGenerationResult> generateBatches(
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

    return BatchGenerationResult.fromJson(response);
  }

  Future<void> updateBatch(
    String accessToken,
    String batchId, {
    String? assignedRiderId,
    bool? isConfirmed,
  }) async {
    await _apiClient.patch(
      '/admin/batches/$batchId',
      accessToken: accessToken,
      data: {
        if (assignedRiderId != null) 'assignedRiderId': assignedRiderId,
        if (isConfirmed != null) 'isConfirmed': isConfirmed,
      },
    );
  }

  Future<List<AdminRiderSummary>> adminRiders(String accessToken) async {
    final response =
        await _apiClient.get('/admin/riders', accessToken: accessToken)
            as List<dynamic>;

    return response
        .map((item) => AdminRiderSummary.fromJson(item as Map<String, dynamic>))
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

  Future<void> registerDeviceToken(
    String accessToken, {
    required String token,
    required String platform,
  }) async {
    await _apiClient.post(
      '/notifications/device-token',
      accessToken: accessToken,
      data: {'token': token, 'platform': platform},
    );
  }

  Future<RiderEarningsSummary> riderEarnings(String accessToken) async {
    final response =
        await _apiClient.get('/rider/earnings', accessToken: accessToken)
            as Map<String, dynamic>;

    return RiderEarningsSummary.fromJson(response);
  }

  Future<RiderDeliveryHistory> riderDeliveries(String accessToken) async {
    final response =
        await _apiClient.get('/rider/deliveries', accessToken: accessToken)
            as Map<String, dynamic>;

    return RiderDeliveryHistory.fromJson(response);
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

  Future<void> markAllNotificationsRead(String accessToken) async {
    await _apiClient.patch(
      '/notifications/read/all',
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

  Future<Map<String, dynamic>> retrainModels(
    String accessToken, {
    String target = 'all',
  }) async {
    final response =
        await _apiClient.post(
              '/admin/ai/retrain',
              accessToken: accessToken,
              data: {'target': target},
            )
            as Map<String, dynamic>;

    return response;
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

  Future<void> recordRiderLocation(
    String accessToken, {
    required double latitude,
    required double longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? recordedAt,
  }) async {
    final data = <String, dynamic>{
      'lat': latitude,
      'lng': longitude,
      'recordedAt': (recordedAt ?? DateTime.now()).toIso8601String(),
    };
    if (accuracy != null) {
      data['accuracy'] = accuracy;
    }
    if (heading != null) {
      data['heading'] = heading;
    }
    if (speed != null) {
      data['speed'] = speed;
    }

    await _apiClient.post(
      '/gps/location',
      accessToken: accessToken,
      data: data,
    );
  }

  Future<RiderLocationSnapshot?> latestRiderLocation(
    String accessToken,
    String riderId,
  ) async {
    final response = await _apiClient.get(
      '/gps/rider/$riderId/latest',
      accessToken: accessToken,
    );

    if (response == null) {
      return null;
    }

    return RiderLocationSnapshot.fromJson(response as Map<String, dynamic>);
  }

  Future<void> acceptIntradayInsertion(
    String accessToken, {
    required String batchId,
    required String orderId,
  }) async {
    await _apiClient.put(
      '/batches/$batchId/insertions/$orderId/accept',
      accessToken: accessToken,
    );
  }

  Future<void> declineIntradayInsertion(
    String accessToken, {
    required String batchId,
    required String orderId,
    required String reason,
  }) async {
    await _apiClient.put(
      '/batches/$batchId/insertions/$orderId/decline',
      accessToken: accessToken,
      data: {'reason': reason},
    );
  }
}
