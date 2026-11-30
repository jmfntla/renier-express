import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/legal.dart';
import '../models/app_models.dart';
import '../models/data_retention.dart';
import '../utils/coverage_zone.dart';
import '../utils/philippine_time.dart';
import '../utils/simulated_clock.dart';
import 'api_client.dart';
import 'offline_cache_storage.dart';

class BackendRepository {
  BackendRepository(this._apiClient);

  final ApiClient _apiClient;
  final Map<String, _CacheEntry<dynamic>> _responseCache = {};
  final Map<String, Future<dynamic>> _inflightRequests = {};
  final OfflineCacheStorage _offlineCache = OfflineCacheStorage();
  final Map<String, DateTime> _servedOfflineAt = {};

  static const Duration _defaultCacheTtl = Duration(minutes: 2);

  /// When the last load for [cacheKey] was served from the persistent
  /// offline snapshot (network unavailable), returns the snapshot time.
  DateTime? offlineDataTimestamp(String cacheKey) =>
      _servedOfflineAt[cacheKey];

  /// Fetches [cacheKey] live, snapshotting the raw response for offline
  /// viewing; falls back to the last snapshot when the fetch fails.
  Future<T> _fetchWithOfflineFallback<T>(
    String cacheKey,
    Future<T> Function() fetch,
  ) async {
    try {
      final value = await fetch();
      _servedOfflineAt.remove(cacheKey);
      return value;
    } catch (_) {
      final snapshot = await _offlineCache.read(cacheKey);
      if (snapshot == null) {
        rethrow;
      }
      _servedOfflineAt[cacheKey] = snapshot.savedAt;
      return snapshot.data as T;
    }
  }

  Future<AccountDeletionRequest?> deletionRequest(String token) async {
    final response = await _apiClient.get(
      '/me/deletion-request',
      accessToken: token,
    );
    return response == null
        ? null
        : AccountDeletionRequest.fromJson(response as Map<String, dynamic>);
  }

  Future<void> requestDeletion(
    String token, {
    required String currentPassword,
    String? reason,
  }) async {
    await _apiClient.post(
      '/me/deletion-request',
      accessToken: token,
      data: {
        'currentPassword': currentPassword,
        if (reason != null) 'reason': reason.trim(),
      },
    );
    _invalidatePrefixes(['admin.deletion-requests']);
  }

  Future<void> cancelDeletionRequest(String token) async {
    await _apiClient.delete('/me/deletion-request', accessToken: token);
    _invalidatePrefixes(['admin.deletion-requests']);
  }

  Future<List<AccountDeletionRequest>> adminDeletionRequests(
    String token, {
    String status = 'pending',
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.deletion-requests.$status',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/deletion-requests?status=$status',
                  accessToken: token,
                )
                as List<dynamic>;
        return response
            .map(
              (item) =>
                  AccountDeletionRequest.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  Future<void> approveDeletionRequest(String token, String id) async {
    await _apiClient.post(
      '/admin/deletion-requests/$id/approve',
      accessToken: token,
    );
    _invalidatePrefixes([
      ..._adminMemberPrefixes,
      'admin.riders',
      'admin.deletion-requests',
    ]);
  }

  Future<void> rejectDeletionRequest(
    String token,
    String id, {
    required String reason,
  }) async {
    await _apiClient.post(
      '/admin/deletion-requests/$id/reject',
      accessToken: token,
      data: {'reason': reason.trim()},
    );
    _invalidatePrefixes(['admin.deletion-requests']);
  }

  void clearCache() {
    _logCache('clear all cache entries');
    _responseCache.clear();
    _inflightRequests.clear();
  }

  Future<void> preloadMemberPrimaryData(String accessToken) async {
    await Future.wait([
      _swallowErrors(memberBookings(accessToken)),
      _swallowErrors(notifications(accessToken)),
    ]);
  }

  Future<void> preloadAdminPrimaryData(String accessToken) async {
    final today = _dateKey(philippineToday());
    final tomorrow = _dateKey(addPhilippineDays(philippineToday(), 1));

    await Future.wait([
      _swallowErrors(pendingMembers(accessToken)),
      _swallowErrors(adminBookings(accessToken)),
      _swallowErrors(adminMembers(accessToken)),
      _swallowErrors(adminRiders(accessToken)),
      _swallowErrors(batches(accessToken, date: today)),
      _swallowErrors(batches(accessToken, date: tomorrow)),
      _swallowErrors(adminDashboard(accessToken)),
      _swallowErrors(notifications(accessToken)),
    ]);
  }

  Future<void> preloadRiderPrimaryData(String accessToken) async {
    await Future.wait([
      _swallowErrors(riderTodayRoute(accessToken)),
      _swallowErrors(riderDeliveries(accessToken)),
      _swallowErrors(riderEarnings(accessToken)),
      _swallowErrors(notifications(accessToken)),
    ]);
  }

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
    String? inviteCode,
  }) async {
    final response =
        await _apiClient.post(
              '/auth/register',
              data: {
                'fullName': fullName.trim(),
                'email': email.trim(),
                'contactNumber': contactNumber.trim(),
                'password': password,
                'acceptedTermsVersion': kCurrentTermsVersion,
                if (dcphIdPhotoPath != null && dcphIdPhotoPath.isNotEmpty)
                  'dcphIdPhotoPath': dcphIdPhotoPath,
                if (inviteCode != null && inviteCode.trim().isNotEmpty)
                  'inviteCode': inviteCode.trim(),
              },
            )
            as Map<String, dynamic>;

    return SessionUser.fromProfileJson(
      response['profile'] as Map<String, dynamic>,
      accessToken: response['accessToken'] as String?,
      refreshToken: response['refreshToken'] as String?,
      expiresAt: response['expiresAt'] as int?,
    );
  }

  Future<Map<String, dynamic>> generateInviteCode(String accessToken) async {
    final response =
        await _apiClient.post('/admin/invite-codes', accessToken: accessToken)
            as Map<String, dynamic>;

    _invalidatePrefixes(['admin.invite-codes']);
    return response;
  }

  Future<List<InviteCodeSummary>> inviteCodes(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.invite-codes.all',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/invite-codes',
                  accessToken: accessToken,
                )
                as List<dynamic>;

        return response
            .map(
              (item) =>
                  InviteCodeSummary.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  Future<Map<String, dynamic>> generateInviteLink(String accessToken) async {
    return generateInviteCode(accessToken);
  }

  /// Asks the backend to mail a 6-digit reset code, returning its own
  /// acknowledgement.
  ///
  /// That wording is deliberately identical for a known email, an unknown one
  /// and a request inside the resend cooldown, so the screen shows what the
  /// server said rather than keeping a second copy of the promise (F65) --
  /// and so this client cannot be used to find out which emails are real.
  Future<String?> requestPasswordReset(String email) async {
    final response = await _apiClient.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
    );
    return _messageOf(response);
  }

  /// Spends the mailed code and sets a new password. The backend revokes every
  /// token issued for the account, so the caller has to sign in afterwards.
  Future<String?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final response = await _apiClient.post(
      '/auth/reset-password',
      data: {
        'email': email.trim(),
        'code': code.trim(),
        'newPassword': newPassword,
      },
    );
    return _messageOf(response);
  }

  /// Confirms the address already on the account.
  Future<String?> verifyEmail(String accessToken, String code) async {
    final response = await _apiClient.post(
      '/me/verify-email',
      accessToken: accessToken,
      data: {'code': code.trim()},
    );
    return _messageOf(response);
  }

  /// Asks for another confirmation code for the address on the account.
  Future<String?> resendEmailVerification(String accessToken) async {
    final response = await _apiClient.post(
      '/me/resend-verification',
      accessToken: accessToken,
    );
    return _messageOf(response);
  }

  /// Pulls a `message` out of a response that may not carry one.
  static String? _messageOf(dynamic response) {
    if (response is Map<String, dynamic>) {
      final message = response['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }

  Future<Map<String, dynamic>> changePassword(
    String accessToken, {
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _apiClient.post(
      '/me/change-password',
      accessToken: accessToken,
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    ) as Map<String, dynamic>;
    return response;
  }

  /// Starts a change of address and returns the address now waiting on a code.
  /// The account keeps its current email until [confirmEmailChange] lands.
  Future<String> changeEmail(
    String accessToken, {
    required String newEmail,
    required String currentPassword,
  }) async {
    final response =
        await _apiClient.post(
              '/me/change-email',
              accessToken: accessToken,
              data: {
                'newEmail': newEmail.trim(),
                'currentPassword': currentPassword,
              },
            )
            as Map<String, dynamic>;
    return response['pendingEmail'] as String? ?? newEmail.trim().toLowerCase();
  }

  /// Finishes a change with the code mailed to the new address, returning the
  /// address the account now signs in with.
  Future<String> confirmEmailChange(String accessToken, String code) async {
    final response =
        await _apiClient.post(
              '/me/change-email/confirm',
              accessToken: accessToken,
              data: {'code': code.trim()},
            )
            as Map<String, dynamic>;
    return response['email'] as String;
  }

  /// Abandons a pending change so the member can start over.
  Future<void> cancelEmailChange(String accessToken) async {
    await _apiClient.delete('/me/change-email', accessToken: accessToken);
  }

  Future<Map<String, dynamic>> updateMyProfile(
    String accessToken, {
    String? fullName,
    String? contactNumber,
    String? avatarPath,
  }) async {
    final response = await _apiClient.patch(
      '/me/profile',
      accessToken: accessToken,
      data: {
        if (fullName != null) 'fullName': fullName.trim(),
        if (contactNumber != null) 'contactNumber': contactNumber.trim(),
        'avatarPath': ?avatarPath,
      },
    ) as Map<String, dynamic>;
    return response;
  }

  Future<Map<String, dynamic>> exportMyData(String token) async {
    return await _apiClient.get(
      '/me/export', accessToken: token,
    ) as Map<String, dynamic>;
  }

  Future<AccountProfile> acceptTerms(String token) async {
    final response = await _apiClient.post(
      '/me/accept-terms',
      accessToken: token,
      data: {'version': kCurrentTermsVersion},
    ) as Map<String, dynamic>;
    return AccountProfile.fromJson(response);
  }

  Future<AccountProfile> completeOnboarding(String accessToken) async {
    final response =
        await _apiClient.post(
              '/me/onboarding/complete',
              accessToken: accessToken,
            )
            as Map<String, dynamic>;
    return AccountProfile.fromJson(response);
  }

  Future<AccountProfile> me(String accessToken) async {
    final response = await _apiClient.get(
      '/me',
      accessToken: accessToken,
    ) as Map<String, dynamic>;
    return AccountProfile.fromJson(response);
  }

  Future<ResultPage<BookingSummary>> _bookingsPage(
    String path,
    String cacheKey,
    String accessToken, {
    required bool forceRefresh,
    int? limit,
    int? offset,
    String? search,
  }) {
    final search0 = search?.trim();
    return _readThroughCache(
      '$cacheKey:${limit ?? ''}:${offset ?? ''}:${search0 ?? ''}',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  path,
                  accessToken: accessToken,
                  queryParameters: {
                    if (limit != null) 'limit': '$limit',
                    if (offset != null) 'offset': '$offset',
                    if (search0 != null && search0.isNotEmpty) 'search': search0,
                  },
                )
                as Map<String, dynamic>;

        return ResultPage.fromJson(response, BookingSummary.fromJson);
      },
    );
  }

  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) {
    return _bookingsPage(
      '/bookings',
      'member.bookings',
      accessToken,
      forceRefresh: forceRefresh,
      limit: limit,
      offset: offset,
      search: search,
    );
  }

  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) {
    return _bookingsPage(
      '/admin/bookings',
      'admin.bookings',
      accessToken,
      forceRefresh: forceRefresh,
      limit: limit,
      offset: offset,
      search: search,
    );
  }

  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'booking.detail:$bookingId',
      forceRefresh: forceRefresh,
      loader: () async {
        final response = await _fetchWithOfflineFallback<Map<String, dynamic>>(
          'booking.detail:$bookingId',
          () async {
            final live =
                await _apiClient.get(
                      '/bookings/$bookingId',
                      accessToken: accessToken,
                    )
                    as Map<String, dynamic>;
            await _offlineCache.save('booking.detail:$bookingId', live);
            return live;
          },
        );

        return BookingDetail.fromJson(response);
      },
    );
  }

  /// Opens a booking's encrypted archive. The server records the unlock with
  /// [reason]. The result is decrypted personal data, so it is deliberately
  /// not cached here or anywhere else: the caller holds it in widget state.
  Future<BookingArchive> unlockBookingArchive(
    String accessToken,
    String bookingId,
    String reason,
  ) async {
    final response =
        await _apiClient.post(
              '/admin/bookings/$bookingId/archive/unlock',
              accessToken: accessToken,
              data: {'reason': reason.trim()},
            )
            as Map<String, dynamic>;
    return BookingArchive.fromJson(response);
  }

  /// Every recorded unlock of a booking's archive, newest first. Not cached:
  /// it has to reflect an unlock that just happened.
  Future<List<BookingArchiveUnlock>> bookingArchiveUnlocks(
    String accessToken,
    String bookingId,
  ) async {
    final response =
        await _apiClient.get(
              '/admin/bookings/$bookingId/archive/unlocks',
              accessToken: accessToken,
            )
            as List<dynamic>;
    return response
        .whereType<Map<String, dynamic>>()
        .map(BookingArchiveUnlock.fromJson)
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

    _invalidatePrefixes(_bookingDataPrefixes);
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

    _invalidatePrefixes(_bookingDataPrefixes);
    return BookingSummary.fromJson(response['order'] as Map<String, dynamic>);
  }

  Future<void> cancelBooking(String accessToken, String bookingId) async {
    await _apiClient.patch(
      '/bookings/$bookingId/cancel',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_bookingDataPrefixes);
  }

  Future<BookingDetail> rescheduleBooking(
    String accessToken,
    String bookingId, {
    String? pickupDate,
    String? deliveryDate,
  }) async {
    final response = await _apiClient.patch(
      '/bookings/$bookingId/reschedule',
      accessToken: accessToken,
      data: {
        if (pickupDate != null) 'pickupDate': pickupDate,
        if (deliveryDate != null) 'deliveryDate': deliveryDate,
      },
    ) as Map<String, dynamic>;
    _invalidatePrefixes(_orderLifecyclePrefixes(bookingId));
    return BookingDetail.fromJson(response);
  }

  Future<BookingDetail> updateBookingContacts(
    String accessToken,
    String bookingId, {
    String? pickupContactName,
    String? pickupContactNumber,
    String? deliveryContactName,
    String? deliveryContactNumber,
  }) async {
    final response = await _apiClient.patch(
      '/bookings/$bookingId/contacts',
      accessToken: accessToken,
      data: {
        if (pickupContactName != null) 'pickupContactName': pickupContactName,
        if (pickupContactNumber != null)
          'pickupContactNumber': pickupContactNumber,
        if (deliveryContactName != null)
          'deliveryContactName': deliveryContactName,
        if (deliveryContactNumber != null)
          'deliveryContactNumber': deliveryContactNumber,
      },
    ) as Map<String, dynamic>;
    _invalidatePrefixes(_orderLifecyclePrefixes(bookingId));
    return BookingDetail.fromJson(response);
  }

  Future<void> rateBooking(
    String accessToken,
    String bookingId, {
    required int stars,
    String? comment,
  }) async {
    await _apiClient.post(
      '/bookings/$bookingId/rating',
      accessToken: accessToken,
      data: {
        'stars': stars,
        if (comment != null && comment.trim().isNotEmpty)
          'comment': comment.trim(),
      },
    );
    _invalidatePrefixes(_orderLifecyclePrefixes(bookingId));
  }

  Future<List<PendingMember>> pendingMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.members.pending',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/members/pending',
                  accessToken: accessToken,
                )
                as List<dynamic>;

        return response
            .map((item) => PendingMember.fromJson(item as Map<String, dynamic>))
            .toList();
      },
    );
  }

  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.members.all',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/admin/members', accessToken: accessToken)
                as List<dynamic>;

        return response
            .map(
              (item) =>
                  AdminMemberSummary.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  Future<String?> getMemberDcphPhotoUrl(
    String accessToken,
    String memberId,
  ) async {
    try {
      final result = await _apiClient.get(
        '/admin/members/$memberId/dcph-photo-url',
        accessToken: accessToken,
      );
      return result['url'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> approveMember(String accessToken, String memberId) async {
    await _apiClient.post(
      '/admin/members/$memberId/verify',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_adminMemberPrefixes);
  }

  Future<void> rejectMember(
    String accessToken,
    String memberId, {
    required String rejectionReason,
  }) async {
    await _apiClient.post(
      '/admin/members/$memberId/reject',
      accessToken: accessToken,
      data: {'rejectionReason': rejectionReason.trim()},
    );
    _invalidatePrefixes(_adminMemberPrefixes);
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
    _invalidatePrefixes(_adminMemberPrefixes);
  }

  Future<void> reactivateMember(String accessToken, String memberId) async {
    await _apiClient.post(
      '/admin/members/$memberId/reactivate',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_adminMemberPrefixes);
  }

  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) {
    final key = 'admin.batches:${date ?? 'all'}';
    return _readThroughCache(
      key,
      forceRefresh: forceRefresh,
      loader: () async {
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
      },
    );
  }

  /// Stops on [date] waiting for a batch: never batched, or removed from one.
  Future<List<BatchStopDetail>> unassignedStops(
    String accessToken, {
    required String date,
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.batches:unassigned:$date',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/batches/unassigned-stops',
                  accessToken: accessToken,
                  queryParameters: {'date': date},
                )
                as List<dynamic>;
        return response
            .map(
              (item) => BatchStopDetail.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  Future<BatchGenerationResult> generateBatches(
    String accessToken, {
    required DateTime date,
    int? maxStopsPerBatch,
    int? minStopsPerBatch,
    List<({String stopId, double lat, double lng})>? excludedAssignments,
    List<String>? availableRiderIds,
  }) async {
    final response =
        await _apiClient.post(
              '/admin/batches/generate',
              accessToken: accessToken,
              data: {
                'date': date.toIso8601String(),
                if (maxStopsPerBatch != null && maxStopsPerBatch > 0)
                  'maxStopsPerBatch': maxStopsPerBatch,
                if (minStopsPerBatch != null && minStopsPerBatch > 0)
                  'minStopsPerBatch': minStopsPerBatch,
                if (excludedAssignments != null &&
                    excludedAssignments.isNotEmpty)
                  'excludedAssignments': excludedAssignments
                      .map(
                        (e) => {'stopId': e.stopId, 'lat': e.lat, 'lng': e.lng},
                      )
                      .toList(),
                if (availableRiderIds != null && availableRiderIds.isNotEmpty)
                  'availableRiderIds': availableRiderIds,
              },
              receiveTimeout: const Duration(seconds: 120),
            )
            as Map<String, dynamic>;

    _invalidatePrefixes(_adminBatchPrefixes);
    return BatchGenerationResult.fromJson(response);
  }

  Future<BookingSummary> adminCreateBooking(
    String accessToken,
    AdminCreateOrderInput input,
  ) async {
    final response =
        await _apiClient.post(
              '/admin/bookings',
              accessToken: accessToken,
              data: input.toJson(),
            )
            as Map<String, dynamic>;

    _invalidatePrefixes(_bookingDataPrefixes);
    // The admin-create endpoint returns the full booking detail; extract top-level fields
    final order = response['order'] as Map<String, dynamic>? ?? response;
    return BookingSummary.fromJson(order);
  }

  Future<BatchPreviewSummary> batchPreviewSummary(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) {
    final dateKey = _dateKey(date);
    return _readThroughCache(
      'admin.batch.preview:$dateKey',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/batches/preview-summary',
                  accessToken: accessToken,
                  queryParameters: {'date': dateKey},
                )
                as Map<String, dynamic>;

        return BatchPreviewSummary.fromJson(response);
      },
    );
  }

  Future<void> discardDraftBatches(
    String accessToken, {
    required DateTime date,
  }) async {
    await _apiClient.post(
      '/admin/batches/discard-drafts',
      accessToken: accessToken,
      data: {'date': date.toIso8601String()},
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<BatchDetail> batchDetail(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.batch.detail:$batchId',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/batches/$batchId',
                  accessToken: accessToken,
                )
                as Map<String, dynamic>;

        return BatchDetail.fromJson(response);
      },
    );
  }

  Future<List<BatchStopDetail>> eligibleStopsForBatch(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.batch.eligible:$batchId',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/batches/$batchId/eligible-stops',
                  accessToken: accessToken,
                )
                as List<dynamic>;

        return response
            .map(
              (item) => BatchStopDetail.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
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
        ...?assignedRiderId == null
            ? null
            : {'assignedRiderId': assignedRiderId},
        ...?isConfirmed == null ? null : {'isConfirmed': isConfirmed},
      },
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> optimizeBatchRoute(String accessToken, String batchId) async {
    await _apiClient.post(
      '/admin/routes/optimize/$batchId',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> splitBatch(
    String accessToken,
    String batchId, {
    required List<String> stopIds,
  }) async {
    await _apiClient.post(
      '/admin/batches/$batchId/split',
      accessToken: accessToken,
      data: {'stopIds': stopIds},
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> mergeBatches(
    String accessToken, {
    required String sourceBatchId,
    required String targetBatchId,
  }) async {
    await _apiClient.post(
      '/admin/batches/merge',
      accessToken: accessToken,
      data: {'sourceBatchId': sourceBatchId, 'targetBatchId': targetBatchId},
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> moveStop(
    String accessToken,
    String stopId, {
    String? targetBatchId,
    int? routeSequenceIndex,
    bool clearBatch = false,
  }) async {
    final data = <String, dynamic>{};
    if (targetBatchId != null) {
      data['targetBatchId'] = targetBatchId;
    }
    if (clearBatch) {
      data['targetBatchId'] = null;
    }
    if (routeSequenceIndex != null) {
      data['routeSequenceIndex'] = routeSequenceIndex;
    }
    await _apiClient.patch(
      '/admin/stops/$stopId/move',
      accessToken: accessToken,
      data: data,
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> deleteBatch(String accessToken, String batchId) async {
    await _apiClient.delete(
      '/admin/batches/$batchId',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<Map<String, dynamic>> createRider(
    String accessToken, {
    required String fullName,
    required String contactNumber,
    required String email,
    required List<String> coverageZone,
    String? vehiclePlate,
  }) async {
    final response =
        await _apiClient.post(
              '/admin/riders',
              accessToken: accessToken,
              data: {
                'fullName': fullName,
                'contactNumber': contactNumber,
                'email': email,
                'coverageZone': coverageZone,
                'vehiclePlate': ?vehiclePlate,
              },
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(const ['admin.riders']);
    return response;
  }

  Future<void> updateRider(
    String accessToken,
    String riderId, {
    String? fullName,
    String? contactNumber,
    String? vehiclePlate,
    List<String>? coverageZone,
  }) async {
    await _apiClient.patch(
      '/admin/riders/$riderId',
      accessToken: accessToken,
      data: {
        'fullName': ?fullName,
        'contactNumber': ?contactNumber,
        'vehiclePlate': ?vehiclePlate,
        'coverageZone': ?coverageZone,
      },
    );
    _invalidatePrefixes(const ['admin.riders']);
  }

  /// Refused with a 409 when an area would be left with no rider, unless
  /// [acknowledgeCoverageGap] says the admin has seen that and wants to go on.
  Future<void> suspendRider(
    String accessToken,
    String riderId, {
    bool acknowledgeCoverageGap = false,
  }) async {
    await _apiClient.post(
      '/admin/riders/$riderId/suspend',
      accessToken: accessToken,
      data: {if (acknowledgeCoverageGap) 'acknowledgeCoverageGap': true},
    );
    _invalidatePrefixes(const ['admin.riders']);
  }

  Future<void> reactivateRider(String accessToken, String riderId) async {
    await _apiClient.post(
      '/admin/riders/$riderId/reactivate',
      accessToken: accessToken,
    );
    _invalidatePrefixes(const ['admin.riders']);
  }

  Future<String> resetRiderPassword(String accessToken, String riderId) async {
    final response =
        await _apiClient.post(
              '/admin/riders/$riderId/reset-password',
              accessToken: accessToken,
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(const ['admin.riders']);
    return response['temporaryPassword'] as String;
  }

  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.riders',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/admin/riders', accessToken: accessToken)
                as List<dynamic>;

        return response
            .map(
              (item) =>
                  AdminRiderSummary.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
  }

  /// Under the `admin.riders` prefix so every rider change invalidates it.
  Future<CoverageReport> adminCoverage(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.riders.coverage',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/admin/coverage', accessToken: accessToken)
                as Map<String, dynamic>;
        return CoverageReport.fromJson(response);
      },
    );
  }

  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'rider.route.today',
      forceRefresh: forceRefresh,
      loader: () async {
        final response = await _fetchWithOfflineFallback<List<dynamic>>(
          'rider.route.today',
          () async {
            final live =
                await _apiClient.get(
                      '/rider/route/today',
                      accessToken: accessToken,
                    )
                    as List<dynamic>;
            await _offlineCache.save('rider.route.today', live);
            return live;
          },
        );

        final routeStops = <RouteStop>[];
        for (final batch in response.cast<Map<String, dynamic>>()) {
          final batchId = batch['id'] as String? ?? '';
          final hub = batch['assignedHub'] as String?;
          final batchCode = batch['batchCode'] as String?;
          final batchDate = batch['batchDate'] as String?;
          final batchDistanceKm = (batch['totalDistanceKm'] as num?)
              ?.toDouble();
          final batchDurationHours = (batch['estimatedDurationHours'] as num?)
              ?.toDouble();
          final stops = batch['stops'] as List<dynamic>? ?? const [];
          routeStops.addAll(
            stops.map(
              (item) => RouteStop.fromJson(
                item as Map<String, dynamic>,
                batchId: batchId,
                hub: hub,
                batchCode: batchCode,
                batchDate: batchDate,
                batchDistanceKm: batchDistanceKm,
                batchDurationHours: batchDurationHours,
              ),
            ),
          );
        }

        routeStops.sort((a, b) => a.sequence.compareTo(b.sequence));
        return routeStops;
      },
    );
  }

  Future<RiderProfileSummary> riderProfile(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'rider.profile',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/rider/profile', accessToken: accessToken)
                as Map<String, dynamic>;

        return RiderProfileSummary.fromJson(response);
      },
    );
  }

  Future<void> setRiderAvailability(
    String accessToken,
    bool isAvailable,
  ) async {
    await _apiClient.patch(
      '/rider/availability',
      accessToken: accessToken,
      data: {'isAvailable': isAvailable},
    );
    _invalidatePrefixes(['rider.profile']);
  }

  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) {
    final cacheKey = 'notifications:${limit ?? ''}:${offset ?? ''}';
    return _readThroughCache(
      cacheKey,
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/notifications',
                  accessToken: accessToken,
                  queryParameters: {
                    if (limit != null) 'limit': '$limit',
                    if (offset != null) 'offset': '$offset',
                  },
                )
                as List<dynamic>;

        return response
            .map(
              (item) => NotificationItem.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      },
    );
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

  /// Stops pushes to this device for the account [accessToken] belongs to.
  /// Called on sign-out so a shared phone stops showing that account's pushes.
  Future<void> releaseDeviceToken(
    String accessToken, {
    required String token,
  }) async {
    await _apiClient.delete(
      '/notifications/device-token',
      accessToken: accessToken,
      data: {'token': token},
    );
  }

  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'rider.earnings',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/rider/earnings', accessToken: accessToken)
                as Map<String, dynamic>;

        return RiderEarningsSummary.fromJson(response);
      },
    );
  }

  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'rider.deliveries',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/rider/deliveries', accessToken: accessToken)
                as Map<String, dynamic>;

        return RiderDeliveryHistory.fromJson(response);
      },
    );
  }

  Future<void> markNotificationRead(
    String accessToken,
    String notificationId,
  ) async {
    await _apiClient.patch(
      '/notifications/$notificationId/read',
      accessToken: accessToken,
    );
    _invalidatePrefixes(['notifications']);
  }

  Future<void> markAllNotificationsRead(String accessToken) async {
    await _apiClient.patch('/notifications/read/all', accessToken: accessToken);
    _invalidatePrefixes(['notifications']);
  }

  Future<void> deleteNotification(
    String accessToken,
    String notificationId,
  ) async {
    await _apiClient.delete(
      '/notifications/$notificationId',
      accessToken: accessToken,
    );
    _invalidatePrefixes(['notifications']);
  }

  Future<void> clearAllNotifications(String accessToken) async {
    await _apiClient.delete('/notifications', accessToken: accessToken);
    _invalidatePrefixes(['notifications']);
  }

  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) {
    final cacheKey = 'admin.dashboard:${from ?? ''}:${to ?? ''}';
    return _readThroughCache(
      cacheKey,
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/analytics/dashboard',
                  accessToken: accessToken,
                  queryParameters: {'from': ?from, 'to': ?to},
                )
                as Map<String, dynamic>;

        return AdminDashboardSummary.fromJson(response);
      },
    );
  }

  Future<RiderAnalyticsSummary> riderAnalytics(
    String accessToken,
    String riderId, {
    String? from,
    String? to,
    bool forceRefresh = false,
  }) {
    final cacheKey = 'admin.analytics.rider:$riderId:${from ?? ''}:${to ?? ''}';
    return _readThroughCache(
      cacheKey,
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/admin/analytics/riders/$riderId',
                  accessToken: accessToken,
                  queryParameters: {'from': ?from, 'to': ?to},
                )
                as Map<String, dynamic>;

        return RiderAnalyticsSummary.fromJson(response);
      },
    );
  }

  Future<String> exportOrdersCsv(
    String accessToken, {
    String? from,
    String? to,
  }) async {
    return _apiClient.getText(
      '/admin/analytics/export/orders.csv',
      accessToken: accessToken,
      queryParameters: {'from': ?from, 'to': ?to},
    );
  }

  Future<AiStatusSummary> aiStatus(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.ai.status',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/admin/ai/status', accessToken: accessToken)
                as Map<String, dynamic>;

        return AiStatusSummary.fromJson(response);
      },
    );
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

    _invalidatePrefixes(['admin.ai.status', 'admin.ai.forecast', 'ai.capacity']);
    return response;
  }

  Future<CapacitySummary> capacity(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) {
    final dateKey = _dateKey(date);
    return _readThroughCache(
      'ai.capacity:$dateKey',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/ai/capacity/$dateKey',
                  accessToken: accessToken,
                )
                as Map<String, dynamic>;

        return CapacitySummary.fromJson(response);
      },
    );
  }

  Future<ForecastSummary> forecast(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'admin.ai.forecast',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/ai/forecast', accessToken: accessToken)
                as Map<String, dynamic>;

        return ForecastSummary.fromJson(response);
      },
    );
  }

  Future<void> updateDailyCapacity(String accessToken, int limit) async {
    await _apiClient.patch(
      '/admin/settings/capacity',
      accessToken: accessToken,
      data: {'limit': limit},
    );
    _invalidatePrefixes(['ai.capacity', 'business.settings']);
  }

  // ── Business settings (single source of truth for pricing) ──────────────────

  Future<BusinessSettings> businessSettings(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'business.settings',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/settings', accessToken: accessToken)
                as Map<String, dynamic>;
        final settings = BusinessSettings.fromJson(response);
        // The backend owns the service area; adopt it so address validation
        // here agrees with what the server will accept.
        setCoverageAreas(settings.coverageAreas);
        return settings;
      },
    );
  }

  Future<DataRetention> adminRetention(String accessToken) async {
    final response = await _apiClient.get('/admin/retention', accessToken: accessToken) as Map<String, dynamic>;
    return DataRetention.fromJson(response);
  }

  Future<DataRetention> updateAdminRetention(String accessToken, {bool? enabled, Map<String, int>? settings}) async {
    final response = await _apiClient.patch('/admin/retention', accessToken: accessToken,
      data: {if (enabled != null) 'enabled': enabled, ...?settings}) as Map<String, dynamic>;
    return DataRetention.fromJson(response);
  }

  Future<RetentionPreview> previewAdminRetention(String accessToken) async {
    final response = await _apiClient.post('/admin/retention/preview', accessToken: accessToken) as Map<String, dynamic>;
    return RetentionPreview.fromJson(response);
  }

  Future<BusinessSettings> updateBusinessSettings(
    String accessToken, {
    int? deliveryFeePhp,
    int? riderCommissionPhp,
    String? cutoffTime,
    int? dailyCapacity,
  }) async {
    final response =
        await _apiClient.patch(
              '/admin/settings',
              accessToken: accessToken,
              data: {
                'deliveryFeePhp': ?deliveryFeePhp,
                'riderCommissionPhp': ?riderCommissionPhp,
                'cutoffTime': ?cutoffTime,
                'dailyCapacity': ?dailyCapacity,
              },
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(['business.settings', 'ai.capacity']);
    return BusinessSettings.fromJson(response);
  }

  // ── Notification preferences ────────────────────────────────────────────────

  Future<NotificationPreferences> notificationPreferences(
    String accessToken, {
    bool forceRefresh = false,
  }) {
    return _readThroughCache(
      'notification.preferences',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get(
                  '/me/notification-preferences',
                  accessToken: accessToken,
                )
                as Map<String, dynamic>;
        return NotificationPreferences.fromJson(response);
      },
    );
  }

  Future<NotificationPreferences> updateNotificationPreferences(
    String accessToken,
    Map<String, dynamic> patch,
  ) async {
    final response =
        await _apiClient.patch(
              '/me/notification-preferences',
              accessToken: accessToken,
              data: patch,
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(['notification.preferences']);
    return NotificationPreferences.fromJson(response);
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
    _invalidatePrefixes(_orderLifecyclePrefixes(orderId));
  }

  Future<void> markBatchArrivedAtHub(
    String accessToken, {
    required String batchId,
  }) async {
    await _apiClient.patch(
      '/batches/$batchId/arrived-at-hub',
      accessToken: accessToken,
    );
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  Future<void> submitPod(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    required String signaturePath,
    required String paymentStatus,
    double? amountCollected,
    String? collectionShortfallReason,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {
    final data = <String, dynamic>{
      'stopId': stopId,
      'photoPath': photoPath,
      'signaturePath': signaturePath,
      'paymentStatus': paymentStatus,
      ...?amountCollected == null ? null : {'amountCollected': amountCollected},
      if (collectionShortfallReason != null &&
          collectionShortfallReason.trim().isNotEmpty)
        'collectionShortfallReason': collectionShortfallReason.trim(),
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
    _invalidatePrefixes(_orderLifecyclePrefixes(orderId));
  }

  Future<void> submitPickupProof(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {
    final data = <String, dynamic>{
      'stopId': stopId,
      'photoPath': photoPath,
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
      '/orders/$orderId/pickup-proof',
      accessToken: accessToken,
      data: data,
    );
    _invalidatePrefixes(_orderLifecyclePrefixes(orderId));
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
      // .toUtc() before serialising: toIso8601String() on a local DateTime
      // emits no zone designator, and the server reads a naive string in its
      // own zone - which stamped every fix from a UTC+8 phone eight hours in
      // the future and made stale positions outrank live ones.
      'recordedAt': (recordedAt ?? SimulatedClock.now())
          .toUtc()
          .toIso8601String(),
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

  /// Live tracking for one booking.
  ///
  /// The rider is resolved server-side from the order, so the client no longer
  /// holds a rider id it could replay against the fleet-wide GPS endpoint.
  Future<DeliveryTracking?> bookingTracking(
    String accessToken,
    String bookingId,
  ) async {
    final response = await _apiClient.get(
      '/bookings/$bookingId/tracking',
      accessToken: accessToken,
    );

    if (response == null) {
      return null;
    }

    return DeliveryTracking.fromJson(response as Map<String, dynamic>);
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
    _invalidatePrefixes(_adminBatchPrefixes);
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
    _invalidatePrefixes(_adminBatchPrefixes);
  }

  // ── Saved addresses ─────────────────────────────────────────────────────────

  Future<List<SavedAddress>> savedAddresses(
    String accessToken, {
    required bool isSender,
    bool forceRefresh = false,
  }) {
    final type = isSender ? 'sender' : 'recipient';
    return _readThroughCache(
      'saved.addresses.$type',
      forceRefresh: forceRefresh,
      loader: () async {
        final response =
            await _apiClient.get('/addresses', accessToken: accessToken)
                as List<dynamic>;
        return response
            .cast<Map<String, dynamic>>()
            .where(
              (j) =>
                  j['addressType'] == type ||
                  (isSender && j['addressType'] == null),
            )
            .map(_backendAddressToSavedAddress)
            .toList();
      },
    );
  }

  Future<SavedAddress> createSavedAddress(
    String accessToken, {
    required SavedAddress address,
    required bool isSender,
  }) async {
    final response =
        await _apiClient.post(
              '/addresses',
              accessToken: accessToken,
              data: _savedAddressToBackendData(address, isSender: isSender),
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(['saved.addresses']);
    return _backendAddressToSavedAddress(response);
  }

  Future<SavedAddress> updateSavedAddress(
    String accessToken, {
    required String id,
    required SavedAddress address,
    required bool isSender,
  }) async {
    final response =
        await _apiClient.patch(
              '/addresses/$id',
              accessToken: accessToken,
              data: _savedAddressToBackendData(address, isSender: isSender),
            )
            as Map<String, dynamic>;
    _invalidatePrefixes(['saved.addresses']);
    return _backendAddressToSavedAddress(response);
  }

  Future<void> deleteSavedAddress(String accessToken, String id) async {
    await _apiClient.delete('/addresses/$id', accessToken: accessToken);
    _invalidatePrefixes(['saved.addresses']);
  }

  static SavedAddress _backendAddressToSavedAddress(
    Map<String, dynamic> json,
  ) {
    return SavedAddress(
      id: json['id'] as String,
      label: json['label'] as String,
      personName: (json['personName'] as String?) ?? '',
      contactNumber: (json['contactNumber'] as String?) ?? '',
      address: json['formattedAddress'] as String,
      lat: (json['latitude'] as num).toDouble(),
      lng: (json['longitude'] as num).toDouble(),
      remarks: json['notes'] as String?,
    );
  }

  static Map<String, dynamic> _savedAddressToBackendData(
    SavedAddress address, {
    required bool isSender,
  }) {
    return {
      'label': address.label,
      'formattedAddress': address.address,
      'latitude': address.lat,
      'longitude': address.lng,
      'personName': address.personName,
      'contactNumber': address.contactNumber,
      // Always present: the backend leaves an omitted field unchanged, so
      // dropping the key when the member cleared the note kept the old note.
      'notes': address.remarks?.trim().isNotEmpty == true
          ? address.remarks!.trim()
          : null,
      'isDefault': false,
      'addressType': isSender ? 'sender' : 'recipient',
    };
  }

  // ─────────────────────────────────────────────────────────────────────────

  Future<T> _readThroughCache<T>(
    String key, {
    required Future<T> Function() loader,
    bool forceRefresh = false,
    Duration ttl = _defaultCacheTtl,
  }) {
    final inflight = _inflightRequests[key];
    if (inflight != null) {
      _logCache('inflight reuse for $key');
      return inflight.then((value) => value as T);
    }

    if (!forceRefresh) {
      final cached = _responseCache[key];
      if (cached != null && !cached.isExpired(ttl)) {
        _logCache(
          'cache hit for $key (${DateTime.now().difference(cached.cachedAt).inMilliseconds}ms old)',
        );
        return Future<T>.value(cached.value as T);
      }
      if (cached != null) {
        _logCache('cache stale for $key');
      } else {
        _logCache('cache miss for $key');
      }
    } else {
      _logCache('force refresh for $key');
    }

    final future = loader().then((value) {
      _responseCache[key] = _CacheEntry<dynamic>(value);
      _logCache('cache store for $key');
      return value;
    });

    _inflightRequests[key] = future;
    return future.whenComplete(() => _inflightRequests.remove(key));
  }

  void _invalidatePrefixes(Iterable<String> prefixes) {
    if (prefixes.isEmpty) {
      return;
    }

    bool matches(String key) {
      for (final prefix in prefixes) {
        if (key.startsWith(prefix)) {
          return true;
        }
      }
      return false;
    }

    final cacheKeys = _responseCache.keys
        .where(matches)
        .toList(growable: false);
    final inflightKeys = _inflightRequests.keys
        .where(matches)
        .toList(growable: false);
    _responseCache.removeWhere((key, _) => matches(key));
    _inflightRequests.removeWhere((key, _) => matches(key));
    if (cacheKeys.isNotEmpty || inflightKeys.isNotEmpty) {
      _logCache(
        'invalidate prefixes ${prefixes.join(', ')} '
        '(cache=${cacheKeys.length}, inflight=${inflightKeys.length})',
      );
    }
  }

  Future<void> _swallowErrors<T>(Future<T> future) async {
    try {
      await future;
    } catch (_) {
      // Warm-up requests should never break the active screen.
    }
  }

  String _dateKey(DateTime date) => philippineDateKey(date);

  void _logCache(String message) {
    if (!kDebugMode) {
      return;
    }
    debugPrint('[CACHE] $message');
  }

  static const List<String> _bookingDataPrefixes = [
    'member.bookings',
    'admin.bookings',
    'booking.detail:',
    'admin.dashboard',
    'admin.batches:',
    'rider.route.today',
    'rider.deliveries',
    'rider.earnings',
    'notifications',
  ];

  static const List<String> _adminMemberPrefixes = [
    'admin.members.pending',
    'admin.members.all',
    'admin.dashboard',
  ];

  static const List<String> _adminBatchPrefixes = [
    'admin.batches:',
    'admin.batch.preview:',
    'admin.batch.detail:',
    'admin.batch.eligible:',
    'admin.bookings',
    'admin.dashboard',
    'rider.route.today',
    'rider.deliveries',
    'rider.earnings',
    'notifications',
  ];

  List<String> _orderLifecyclePrefixes(String orderId) {
    return [
      'member.bookings',
      'admin.bookings',
      'booking.detail:$orderId',
      'admin.dashboard',
      'admin.batches:',
      'rider.route.today',
      'rider.deliveries',
      'rider.earnings',
      'notifications',
    ];
  }
}

class _CacheEntry<T> {
  _CacheEntry(this.value) : cachedAt = DateTime.now();

  final T value;
  final DateTime cachedAt;

  bool isExpired(Duration ttl) => DateTime.now().difference(cachedAt) > ttl;
}
