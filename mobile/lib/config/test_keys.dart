import 'package:flutter/widgets.dart';

class TestKeys {
  const TestKeys._();

  static const dataExportShare = ValueKey('account.data_export.share');
  static const dataExportCopy = ValueKey('account.data_export.copy');
  static const dataExportClose = ValueKey('account.data_export.close');
  static const termsUpdateTerms = ValueKey('account.terms_update.terms');
  static const termsUpdatePrivacy = ValueKey('account.terms_update.privacy');
  static const termsUpdateSignOut = ValueKey('account.terms_update.sign_out');
  static const downloadMyData = ValueKey('account.download_my_data');
  static const termsUpdateAccept = ValueKey('account.terms_update.accept');
  static const termsUpdateDownload = ValueKey('account.terms_update.download');

  static const accountDeleteBack = ValueKey('account.delete.back');
  static const accountDeleteReason = ValueKey('account.delete.reason');
  static const accountDeletePassword = ValueKey('account.delete.password');
  static const accountDeleteVisibility = ValueKey('account.delete.visibility');
  static const accountDeleteSubmit = ValueKey('account.delete.submit');
  static const accountDeleteCancel = ValueKey('account.delete.cancel');
  static const accountDeleteRetry = ValueKey('account.delete.retry');
  static const adminDeletionRequestsBack = ValueKey(
    'admin.deletion_requests.back',
  );
  static const adminDeletionRequestsRetry = ValueKey(
    'admin.deletion_requests.retry',
  );
  static const adminDeletionRequestsReason = ValueKey(
    'admin.deletion_requests.reason',
  );
  static const adminDeletionRequestsRejectConfirm = ValueKey(
    'admin.deletion_requests.reject_confirm',
  );
  static const adminDeletionRequestsRejectCancel = ValueKey(
    'admin.deletion_requests.reject_cancel',
  );
  static ValueKey<String> adminDeletionRequestsApprove(String id) =>
      ValueKey('admin.deletion_requests.approve.$id');
  static ValueKey<String> adminDeletionRequestsReject(String id) =>
      ValueKey('admin.deletion_requests.reject.$id');
  static const memberProfileDeleteAccount = ValueKey(
    'member.profile.delete_account',
  );
  static const riderProfileDeleteAccount = ValueKey(
    'rider.profile.delete_account',
  );
  static const adminProfileDeleteAccount = ValueKey(
    'admin.profile.delete_account',
  );
  static const adminProfileDeletionRequests = ValueKey(
    'admin.profile.deletion_requests',
  );
  static const bookingDetailReferenceCopy = ValueKey('booking_detail.reference.copy');
  static const riderDeliveryReferenceCopy = ValueKey('rider.delivery.reference.copy');
  static ValueKey<String> adminOrderReferenceCopy(String orderId) =>
      ValueKey('admin.orders.reference.copy.$orderId');
  static const bookingItemWeightUnit = ValueKey('booking.item_weight_unit');
  static const adminCreateOrderItemWeightUnit = ValueKey('admin.create_order.item_weight_unit');

  static String identifierFor(Key key) {
    if (key is ValueKey<String>) {
      return key.value;
    }
    throw ArgumentError(
      'TestKeys.identifierFor only supports ValueKey<String> instances.',
    );
  }

  static Widget semantics(Key key, Widget child) {
    return Semantics(
      identifier: identifierFor(key),
      container: true,
      child: child,
    );
  }

  static const adminProfileRetention = ValueKey('admin.profile.retention');
  static const adminRetentionEnabled = ValueKey('admin.retention.enabled');
  static const adminRetentionSave = ValueKey('admin.retention.save');
  static const adminRetentionPreview = ValueKey('admin.retention.preview');
  static const adminRetentionConfirm = ValueKey('admin.retention.confirm');
  static const adminRetentionCancel = ValueKey('admin.retention.cancel');
  static const adminRetentionBack = ValueKey('admin.retention.back');
  static const adminRetentionRetry = ValueKey('admin.retention.retry');
  static const adminRetentionOrders = ValueKey('admin.retention.orders');
  static const adminRetentionEvidence = ValueKey('admin.retention.evidence');
  static const adminRetentionNotifications = ValueKey('admin.retention.notifications');
  static const adminRetentionAuthCodes = ValueKey('admin.retention.auth_codes');
  static const adminRetentionDeviceTokens = ValueKey('admin.retention.device_tokens');

  static const adminCreateOrderStepIndicator = ValueKey(
    'admin.create_order.step_indicator',
  );
  static const adminCreateOrderNext = ValueKey('admin.create_order.next');
  static const adminCreateOrderBack = ValueKey('admin.create_order.back');
  static const adminCreateOrderHeaderBack = ValueKey(
    'admin.create_order.header_back',
  );
  static const adminCreateOrderSubmit = ValueKey('admin.create_order.submit');
  static const adminCreateOrderReviewEditAddresses = ValueKey(
    'admin.create_order.review.edit_addresses',
  );
  static const adminCreateOrderReviewEditParcel = ValueKey(
    'admin.create_order.review.edit_parcel',
  );
  static const adminCreateOrderReviewEditSchedule = ValueKey(
    'admin.create_order.review.edit_schedule',
  );
  static const adminCreateOrderSenderName = ValueKey(
    'admin.create_order.sender_name',
  );
  static const adminCreateOrderSenderContact = ValueKey(
    'admin.create_order.sender_contact',
  );
  static const adminCreateOrderPickupAddress = ValueKey(
    'admin.create_order.pickup_address',
  );
  static const adminCreateOrderDropoffAddress = ValueKey(
    'admin.create_order.dropoff_address',
  );
  static const adminCreateOrderRecipientName = ValueKey(
    'admin.create_order.recipient_name',
  );
  static const adminCreateOrderRecipientContact = ValueKey(
    'admin.create_order.recipient_contact',
  );
  static const adminCreateOrderItemDescription = ValueKey(
    'admin.create_order.item_description',
  );
  static const adminCreateOrderItemLength = ValueKey(
    'admin.create_order.item_length',
  );
  static const adminCreateOrderItemWidth = ValueKey(
    'admin.create_order.item_width',
  );
  static const adminCreateOrderItemHeight = ValueKey(
    'admin.create_order.item_height',
  );
  static const adminCreateOrderItemWeight = ValueKey(
    'admin.create_order.item_weight',
  );
  static const adminCreateOrderPaymentOnDelivery = ValueKey(
    'admin.create_order.payment_on_delivery',
  );
  static const adminCreateOrderCodAmount = ValueKey(
    'admin.create_order.cod_amount',
  );
  static const adminCreateOrderPickupDate = ValueKey(
    'admin.create_order.pickup_date',
  );
  static const adminCreateOrderDeliveryDate = ValueKey(
    'admin.create_order.delivery_date',
  );
  static const savedAddressesAdd = ValueKey('saved_addresses.add');
  static const savedAddressesDialogLabel = ValueKey(
    'saved_addresses.dialog.label',
  );
  static const savedAddressesDialogAddress = ValueKey(
    'saved_addresses.dialog.address',
  );
  static const savedAddressesDialogName = ValueKey(
    'saved_addresses.dialog.name',
  );
  static const savedAddressesDialogContact = ValueKey(
    'saved_addresses.dialog.contact',
  );
  static const savedAddressesDialogNotes = ValueKey(
    'saved_addresses.dialog.notes',
  );
  static const savedAddressesDialogCancel = ValueKey(
    'saved_addresses.dialog.cancel',
  );
  static const savedAddressesDialogSave = ValueKey(
    'saved_addresses.dialog.save',
  );
  static const onboardingNext = ValueKey('onboarding.next');
  static const onboardingSkip = ValueKey('onboarding.skip');
  static const onboardingBookDelivery = ValueKey('onboarding.book_delivery');
  static const onboardingExploreFirst = ValueKey('onboarding.explore_first');
  static const notificationsBack = ValueKey('notifications.back');
  static const notificationsClearAllCancel = ValueKey(
    'notifications.clear_all.cancel',
  );
  static const notificationsClearAllConfirm = ValueKey(
    'notifications.clear_all.confirm',
  );

  static ValueKey<String> notificationDismiss(String notificationId) =>
      ValueKey('notification-dismiss-$notificationId');

  static ValueKey<String> adminCreateOrderTimeWindowOption(String window) =>
      ValueKey('admin.create_order.time_window.$window');

  static const loginEmail = ValueKey('login.email');
  static const loginPassword = ValueKey('login.password');
  static const loginSubmit = ValueKey('login.submit');
  static const loginForgotPassword = ValueKey('login.forgot_password');
  static const loginRegisterLink = ValueKey('login.register_link');
  static const accountStatusLogout = ValueKey('account_status.logout');

  static const forgotPasswordEmail = ValueKey('forgot_password.email');
  static const forgotPasswordSubmit = ValueKey('forgot_password.submit');
  static const forgotPasswordResult = ValueKey('forgot_password.result');
  static const forgotPasswordCode = ValueKey('forgot_password.code');
  static const forgotPasswordNewPassword = ValueKey(
    'forgot_password.new_password',
  );
  static const forgotPasswordConfirm = ValueKey('forgot_password.confirm');
  static const forgotPasswordBackToLogin = ValueKey(
    'forgot_password.back_to_login',
  );

  static const verifyEmailCode = ValueKey('verify_email.code');
  static const verifyEmailSubmit = ValueKey('verify_email.submit');
  static const verifyEmailResend = ValueKey('verify_email.resend');
  static const verifyEmailBanner = ValueKey('verify_email.banner');

  static const registerFullName = ValueKey('register.full_name');
  static const registerInviteCode = ValueKey('register.invite_code');
  static const registerEmail = ValueKey('register.email');
  static const registerContact = ValueKey('register.contact');
  static const registerPassword = ValueKey('register.password');
  static const registerConfirmPassword = ValueKey('register.confirm_password');
  static const registerTerms = ValueKey('register.terms');
  static const registerSubmit = ValueKey('register.submit');
  static const registerNext = ValueKey('register.next');
  static const registerBack = ValueKey('register.back');
  static const registerHeaderBack = ValueKey('register.header_back');
  static const registerReviewEditDetails = ValueKey(
    'register.review.edit_details',
  );
  static const registerReviewEditPassword = ValueKey(
    'register.review.edit_password',
  );
  static const registerReviewEditMembership = ValueKey(
    'register.review.edit_membership',
  );
  static const registerStepIndicator = ValueKey('register.step_indicator');
  static const pendingApprovalHeader = ValueKey('pending.approval.header');
  static const pendingApprovalStatus = ValueKey('pending.approval.status');

  static const memberHomeActiveSection = ValueKey('member.home.section.active');
  static const memberHomeRecentSection = ValueKey('member.home.section.recent');
  static const memberHomeBookDelivery = ValueKey('member.home.book_delivery');
  static const memberHomeViewAllActive = ValueKey(
    'member.home.view_all_active',
  );
  static const memberHomeViewAllRecent = ValueKey(
    'member.home.view_all_recent',
  );
  static const memberHomeEmptyActive = ValueKey('member.home.empty_active');
  static const memberHomeEmptyRecent = ValueKey('member.home.empty_recent');

  static const memberOrdersHeader = ValueKey('member.orders.header');
  static const memberOrdersRefresh = ValueKey('member.orders.refresh');
  static const memberOrdersFilterAll = ValueKey('member.orders.filter.all');
  static const memberOrdersFilterActive = ValueKey(
    'member.orders.filter.active',
  );
  static const memberOrdersFilterDelivered = ValueKey(
    'member.orders.filter.delivered',
  );
  static const memberOrdersFilterCancelled = ValueKey(
    'member.orders.filter.cancelled',
  );
  static const memberOrdersEmpty = ValueKey('member.orders.empty');
  static const memberOrdersEmptyFirstRun = ValueKey(
    'member.orders.empty.first_run',
  );
  static const memberOrdersBookFirst = ValueKey('member.orders.book_first');

  static const memberNotificationsHeader = ValueKey(
    'member.notifications.header',
  );
  static const memberNotificationsEmpty = ValueKey(
    'member.notifications.empty',
  );

  static const memberProfileHeader = ValueKey('member.profile.header');
  static const memberProfileEditProfile = ValueKey(
    'member.profile.edit_profile',
  );
  static const memberProfileSavedAddresses = ValueKey(
    'member.profile.saved_addresses',
  );
  static const memberProfileChangeEmail = ValueKey(
    'member.profile.change_email',
  );
  static const memberProfileChangePassword = ValueKey(
    'member.profile.change_password',
  );
  static const memberProfilePushNotifications = ValueKey(
    'member.profile.push_notifications',
  );
  static const memberProfileHelpFaqs = ValueKey('member.profile.help_faqs');
  static const memberProfileDeliveryGuidelines = ValueKey(
    'member.profile.delivery_guidelines',
  );
  static const memberProfileContactSupport = ValueKey(
    'member.profile.contact_support',
  );
  static const memberProfileTermsOfService = ValueKey(
    'member.profile.terms_of_service',
  );
  static const memberProfilePrivacyPolicy = ValueKey(
    'member.profile.privacy_policy',
  );
  static const memberProfileLogout = ValueKey('member.profile.logout');

  static const adminHomeInviteCodes = ValueKey('admin.home.invite_codes');
  static const adminProfileHeader = ValueKey('admin.profile.header');
  static const adminProfileAnalytics = ValueKey('admin.profile.analytics');
  static const adminProfileCutoffTime = ValueKey('admin.profile.cutoff_time');
  static const adminProfileCapacity = ValueKey('admin.profile.capacity');
  static const adminProfileDeliveryFee = ValueKey('admin.profile.delivery_fee');
  static const adminProfilePushPreferences = ValueKey(
    'admin.profile.push_preferences',
  );
  static const adminProfileExport = ValueKey('admin.profile.export');
  static const adminProfileEditProfile = ValueKey('admin.profile.edit_profile');
  static const adminProfileChangeEmail = ValueKey('admin.profile.change_email');
  static const adminProfileChangePassword = ValueKey(
    'admin.profile.change_password',
  );
  static const adminProfileHelpFaqs = ValueKey('admin.profile.help_faqs');
  static const adminProfileDeliveryGuidelines = ValueKey(
    'admin.profile.delivery_guidelines',
  );
  static const adminProfileContactSupport = ValueKey(
    'admin.profile.contact_support',
  );
  static const adminProfileTermsOfService = ValueKey(
    'admin.profile.terms_of_service',
  );
  static const adminProfilePrivacyPolicy = ValueKey(
    'admin.profile.privacy_policy',
  );
  static const adminProfileLogout = ValueKey('admin.profile.logout');

  static const riderProfileHeader = ValueKey('rider.profile.header');
  static const riderProfileEdit = ValueKey('rider.profile.edit');
  static const riderProfileAvailabilityToggle = ValueKey(
    'rider.profile.availability_toggle',
  );
  static const riderProfileChangeEmail = ValueKey('rider.profile.change_email');
  static const riderProfileChangePassword = ValueKey(
    'rider.profile.change_password',
  );
  static const riderProfilePushNotifications = ValueKey(
    'rider.profile.push_notifications',
  );
  // `riderProfileHelp` keys the Contact Support row. It kept its original key
  // and route when the row moved into the Support & Info group.
  static const riderProfileHelp = ValueKey('rider.profile.help');
  static const riderProfileHelpFaqs = ValueKey('rider.profile.help_faqs');
  static const riderProfileDeliveryGuidelines = ValueKey(
    'rider.profile.delivery_guidelines',
  );
  static const riderProfileTermsOfService = ValueKey(
    'rider.profile.terms_of_service',
  );
  static const riderProfilePrivacyPolicy = ValueKey(
    'rider.profile.privacy_policy',
  );
  static const riderProfileLogout = ValueKey('rider.profile.logout');
  static const riderProfileRetry = ValueKey('rider.profile.retry');

  static const bookingStepIndicator = ValueKey('booking.step_indicator');
  static const bookingNext = ValueKey('booking.next');
  static const bookingBack = ValueKey('booking.back');
  static const bookingHeaderBack = ValueKey('booking.header_back');
  static const bookingReviewEditAddresses = ValueKey(
    'booking.review.edit_addresses',
  );
  static const bookingReviewEditParcel = ValueKey('booking.review.edit_parcel');
  static const bookingReviewEditSchedule = ValueKey(
    'booking.review.edit_schedule',
  );
  static const bookingSenderName = ValueKey('booking.sender_name');
  static const bookingSenderContact = ValueKey('booking.sender_contact');
  static const bookingSavedSender = ValueKey('booking.saved_sender');
  static const bookingSavedRecipient = ValueKey('booking.saved_recipient');
  static const bookingSaveSender = ValueKey('booking.save_sender');
  static const bookingSaveRecipient = ValueKey('booking.save_recipient');
  static const bookingRemarks = ValueKey('booking.remarks');
  static const bookingCodToggle = ValueKey('booking.cod_toggle');
  static const bookingCodAmount = ValueKey('booking.cod_amount');
  static const bookingSaveAddressLabel = ValueKey('booking.save_address.label');
  static const bookingSaveAddressCancel = ValueKey(
    'booking.save_address.cancel',
  );
  static const bookingSaveAddressConfirm = ValueKey(
    'booking.save_address.confirm',
  );
  static const bookingSavedAddressAddNew = ValueKey(
    'booking.saved_address.add_new',
  );
  static ValueKey<String> bookingSavedAddress(
    String id, {
    required bool isSender,
  }) => ValueKey(
    'booking.saved_address.${isSender ? "sender" : "recipient"}.$id',
  );
  static ValueKey<String> bookingDeleteSavedAddress(
    String id, {
    required bool isSender,
  }) => ValueKey(
    'booking.saved_address.delete.${isSender ? "sender" : "recipient"}.$id',
  );
  static ValueKey<String> bookingTimeWindowOption(String value) =>
      ValueKey('booking.time_window.$value');

  static const bookingPickupAddress = ValueKey('booking.pickup_address');
  static const bookingRecipientName = ValueKey('booking.recipient_name');
  static const bookingRecipientContact = ValueKey('booking.recipient_contact');
  static const bookingDropoffAddress = ValueKey('booking.dropoff_address');
  static const bookingItemDescription = ValueKey('booking.item_description');
  static const bookingItemLength = ValueKey('booking.item_length');
  static const bookingItemWidth = ValueKey('booking.item_width');
  static const bookingItemHeight = ValueKey('booking.item_height');
  static const bookingItemWeight = ValueKey('booking.item_weight');
  static const bookingFragileToggle = ValueKey('booking.fragile_toggle');
  static const bookingUprightToggle = ValueKey('booking.upright_toggle');
  static const bookingHandlingNotes = ValueKey('booking.handling_notes');
  static const bookingTimeWindow = ValueKey('booking.time_window');
  static const bookingPickupDate = ValueKey('booking.pickup_date');
  static const bookingDeliveryDate = ValueKey('booking.delivery_date');
  static const bookingIntradayToggle = ValueKey('booking.intraday_toggle');
  static const bookingSubmit = ValueKey('booking.submit');
  static const addressSearch = ValueKey('address.search');
  static const addressUseAddress = ValueKey('address.use_address');

  static const bookingDetailStatus = ValueKey('booking.detail.status');
  static const bookingDetailPodSection = ValueKey('booking.detail.pod_section');
  static const bookingCancel = ValueKey('booking.cancel');

  static const riderContinueDelivery = ValueKey('rider.home.continue_delivery');
  static const riderRemarks = ValueKey('rider.status.remarks');
  static const riderPrimaryAction = ValueKey('rider.status.primary_action');
  static const riderSecondaryAction = ValueKey('rider.status.secondary_action');

  static const podCameraButton = ValueKey('pod.camera.capture');
  static const podUseTestPhoto = ValueKey('pod.use_test_photo');
  static const podSignaturePad = ValueKey('pod.signature.pad');
  static const podUseTestSignature = ValueKey('pod.use_test_signature');
  static const podReceivedBy = ValueKey('pod.received_by');
  static const podRemarks = ValueKey('pod.remarks');
  static const podPaymentStatus = ValueKey('pod.payment_status');
  static const podSubmit = ValueKey('pod.submit');
  static const popCameraButton = ValueKey('pop.camera.capture');
  static const popUseTestPhoto = ValueKey('pop.use_test_photo');
  static const popRemarks = ValueKey('pop.remarks');
  static const popSubmit = ValueKey('pop.submit');

  static const adminGenerateBatches = ValueKey('admin.batches.generate');
  static const adminManageBatchesTab = ValueKey('admin.manage.tab.batches');
  static const adminManageMembersTab = ValueKey('admin.manage.tab.members');
  static const adminManageSearch = ValueKey('admin.manage.search');
  static const notificationsMarkAllRead = ValueKey(
    'notifications.mark_all_read',
  );
  static const notificationsClearAll = ValueKey('notifications.clear_all');
  static const notificationsLoadMore = ValueKey('notifications.load_more');

  static const accountBack = ValueKey('account.back');
  static const accountConfirmPassword = ValueKey('account.confirm_password');
  static const accountContact = ValueKey('account.contact');
  static const accountCurrentPassword = ValueKey('account.current_password');
  static const accountFullName = ValueKey('account.full_name');
  static const accountChangeEmailCode = ValueKey('account.change_email.code');
  static const accountNewEmail = ValueKey('account.new_email');
  static const accountNewPassword = ValueKey('account.new_password');
  static const accountOldPassword = ValueKey('account.old_password');
  static ValueKey<String> accountPasswordVisibility(String slot) =>
      ValueKey('account.password_visibility.$slot');
  static const accountSubmit = ValueKey('account.submit');
  static const accountUseDifferentEmail = ValueKey(
    'account.use_different_email',
  );
  static const addressClearSearch = ValueKey('address.clear_search');
  static const addressMapZoomIn = ValueKey('address.map_zoom_in');
  static const addressMapZoomOut = ValueKey('address.map_zoom_out');
  static const addressPickerClose = ValueKey('address.picker_close');
  static const addressPickerUse = ValueKey('address.picker_use');
  static const addressUseLocation = ValueKey('address.use_current_location');
  static const adminAiForecastEmpty = ValueKey(
    'admin.ai_insights.forecast_empty',
  );
  static const adminAiInsightsError = ValueKey('admin.ai_insights.error');
  static const adminBatchAddOrders = ValueKey('admin.batch.add_orders');
  static const adminBatchAddToBatch = ValueKey('admin.batch.add_to_batch');
  static const adminBatchChangeRider = ValueKey('admin.batch.change_rider');
  static const adminBatchEditRoute = ValueKey('admin.batch.edit_route');
  static const adminBatchError = ValueKey('admin.batch.error');
  static const adminBatchListEmpty = ValueKey('admin.batch.list_empty');
  static const adminBatchListError = ValueKey('admin.batch.list_error');
  static const adminBatchMenu = ValueKey('admin.batch.menu');
  static const adminBatchMergeEmpty = ValueKey('admin.batch.merge_empty');
  static const adminBatchMergeError = ValueKey('admin.batch.merge_error');
  static const adminBatchMergeSubmit = ValueKey('admin.batch.merge_submit');
  static const adminBatchMoveStopSubmit = ValueKey(
    'admin.batch.move_stop_submit',
  );
  static const adminBatchOptimizeInline = ValueKey(
    'admin.batch.optimize_inline',
  );
  static const adminBatchOrdersClose = ValueKey('admin.batch.orders_close');
  static const adminBatchOrdersEmpty = ValueKey('admin.batch.orders_empty');
  static const adminBatchOrdersError = ValueKey('admin.batch.orders_error');
  static const adminBatchOrdersRetry = ValueKey('admin.batch.orders_retry');
  static const adminBatchOrdersSearch = ValueKey('admin.batch.orders_search');
  static const adminBatchRetry = ValueKey('admin.batch.retry');
  static const adminBatchRiderConfirm = ValueKey('admin.batch.rider_confirm');
  static const adminBatchRouteSave = ValueKey('admin.batch.route_save');
  static const adminBatchRunVrp = ValueKey('admin.batch.run_vrp');
  static const adminBatchSplitClear = ValueKey('admin.batch.split_clear');
  static const adminBatchSplitClose = ValueKey('admin.batch.split_close');
  static const adminBatchSplitSelectAll = ValueKey(
    'admin.batch.split_select_all',
  );
  static const adminBatchSplitSubmit = ValueKey('admin.batch.split_submit');
  static ValueKey<String> adminBatchStopMove(String stopId) =>
      ValueKey('admin.batch.stop_move.$stopId');
  static ValueKey<String> adminBatchStopRemove(String stopId) =>
      ValueKey('admin.batch.stop_remove.$stopId');
  static ValueKey<String> adminFlowAssignConfirm(String stopId) =>
      ValueKey('admin.flow.assign_confirm.$stopId');
  static const adminFlowAssignManually = ValueKey('admin.flow.assign_manually');
  static const adminFlowAssignSubmit = ValueKey('admin.flow.assign_submit');
  static const adminFlowBack = ValueKey('admin.flow.back');
  static const adminFlowBackReview = ValueKey('admin.flow.back_review');
  static const adminFlowBackToDashboard = ValueKey(
    'admin.flow.back_to_dashboard',
  );
  static const adminFlowCancel = ValueKey('admin.flow.cancel');
  static const adminFlowCancelStep = ValueKey('admin.flow.cancel_step');
  static const adminFlowConfirmAssign = ValueKey('admin.flow.confirm_assign');
  static const adminFlowContinue = ValueKey('admin.flow.continue');
  static const adminFlowDateError = ValueKey('admin.flow.date_error');
  static const adminFlowDialogCancel = ValueKey('admin.flow.dialog_cancel');
  static const adminFlowDialogConfirm = ValueKey('admin.flow.dialog_confirm');
  static const adminFlowDone = ValueKey('admin.flow.done');
  static const adminFlowPickDate = ValueKey('admin.flow.pick_date');
  static const adminFlowRegenCancel = ValueKey('admin.flow.regen_cancel');
  static const adminFlowRegenConfirm = ValueKey('admin.flow.regen_confirm');
  static const adminFlowRegenerate = ValueKey('admin.flow.regenerate');
  static const adminFlowRegenerateOpen = ValueKey('admin.flow.regenerate_open');
  static const adminFlowReset = ValueKey('admin.flow.reset');
  static const adminFlowRetry = ValueKey('admin.flow.retry');
  static const adminFlowReviewEmpty = ValueKey('admin.flow.review_empty');
  static const adminFlowRiderPickSubmit = ValueKey(
    'admin.flow.rider_pick_submit',
  );
  static const adminFlowRidersEmpty = ValueKey('admin.flow.riders_empty');
  static const adminFlowSelectBatchHint = ValueKey(
    'admin.flow.select_batch_hint',
  );
  static const adminFlowUseRider = ValueKey('admin.flow.use_rider');
  static const adminFlowViewBatches = ValueKey('admin.flow.view_batches');
  static const adminHomeAiInsights = ValueKey('admin.home.ai_insights');
  static const adminHomeError = ValueKey('admin.home.error');
  static const adminHomeGenerateInvite = ValueKey('admin.home.generate_invite');
  static const adminHomeNewManualDelivery = ValueKey(
    'admin.home.new_manual_delivery',
  );
  static const adminHomeStatBatches = ValueKey('admin.home.stat.batches');
  static const adminHomeStatDeliveries = ValueKey('admin.home.stat.deliveries');
  static const adminHomeStatPending = ValueKey('admin.home.stat.pending');
  static const adminHomeStatRiders = ValueKey('admin.home.stat.riders');
  static const adminHomeViewAllOrders = ValueKey('admin.home.view_all_orders');
  static ValueKey<String> adminInviteCopy(String inviteId) =>
      ValueKey('admin.invite.copy.$inviteId');
  static const adminInviteDialogClose = ValueKey('admin.invite_dialog.close');
  static const adminInviteDialogCopy = ValueKey('admin.invite_dialog.copy');
  static const adminInviteEmpty = ValueKey('admin.invite.empty');
  static const adminInviteError = ValueKey('admin.invite.error');
  static const adminInviteStatExpired = ValueKey('admin.invite.stat_expired');
  static const adminInviteStatPending = ValueKey('admin.invite.stat_pending');
  static const adminInviteStatUsed = ValueKey('admin.invite.stat_used');
  static const adminProfileCapacityCancel = ValueKey(
    'admin.profile.capacity_cancel',
  );
  static const adminProfileCapacityField = ValueKey(
    'admin.profile.capacity_field',
  );
  static const adminProfileCapacitySave = ValueKey(
    'admin.profile.capacity_save',
  );
  static const adminProfileCutoffCancel = ValueKey(
    'admin.profile.cutoff_cancel',
  );
  static const adminProfileCutoffField = ValueKey('admin.profile.cutoff_field');
  static const adminProfileCutoffSave = ValueKey('admin.profile.cutoff_save');
  static const adminProfileFeeCancel = ValueKey('admin.profile.fee_cancel');
  static const adminProfileFeeField = ValueKey('admin.profile.fee_field');
  static const adminProfileFeeSave = ValueKey('admin.profile.fee_save');
  static const forgotPasswordBack = ValueKey('forgot_password.back');
  static const forgotPasswordRepeat = ValueKey('forgot_password.repeat');
  static const forgotPasswordUseOther = ValueKey(
    'forgot_password.use_different_email',
  );
  static const forgotPasswordVisibility = ValueKey(
    'forgot_password.password_visibility',
  );
  static const loginPasswordVisibility = ValueKey('login.password_visibility');
  static const memberOrdersError = ValueKey('member.orders.error');
  static const memberOrdersRetry = ValueKey('member.orders.retry');
  static const memberOrdersSearch = ValueKey('member.orders.search');
  static const memberOrdersSearchClear = ValueKey('member.orders.search_clear');
  static ValueKey<String> notificationPreferencesSwitch(
    String category,
    String channel,
  ) => ValueKey('notification_preferences.$category.$channel');

  static const notificationPrefsBack = ValueKey('notification_prefs.back');
  static const notificationPrefsError = ValueKey('notification_prefs.error');
  static const notificationPrefsRetry = ValueKey('notification_prefs.retry');
  static const riderEarningsBack = ValueKey('rider.earnings.back');
  static const riderEarningsEmpty = ValueKey('rider.earnings.empty');
  static const riderEarningsError = ValueKey('rider.earnings.error');
  static const riderHistoryEmpty = ValueKey('rider.history.empty');
  static const riderHistoryError = ValueKey('rider.history.error');

  /// Identifies a history filter option by its value.
  static ValueKey<String> riderHistoryFilter(String value) =>
      ValueKey('rider.history.filter.$value');

  /// Filter chips, renamed from load-more because this screen has no pagination.
  static ValueKey<String> riderHistoryFilterChip(String slot) =>
      ValueKey('rider.history.filter_chip.$slot');
  static const riderHistoryRangeEmpty = ValueKey('rider.history.range_empty');
  static const riderHomeAccept = ValueKey('rider.home.accept');
  static const riderHomeActiveBatchOpen = ValueKey(
    'rider.home.active_batch_open',
  );
  static const riderHomeDecline = ValueKey('rider.home.decline');
  static const riderHomeEarningsCard = ValueKey('rider.home.earnings_card');
  static const riderHomeError = ValueKey('rider.home.error');
  static const riderHomeNoActiveBatch = ValueKey('rider.home.no_active_batch');
  static const riderHomeNoBatches = ValueKey('rider.home.no_batches');

  /// Identifies the View Batch action for one batch.
  static ValueKey<String> riderHomeViewBatch(String batchId) =>
      ValueKey('rider.home.view_batch.$batchId');
  static const riderPickupBack = ValueKey('rider.pickup.back');
  static const riderPickupError = ValueKey('rider.pickup.error');
  static const riderPickupNotFound = ValueKey('rider.pickup.not_found');
  static const riderPodAmount = ValueKey('rider.pod.amount');
  static const riderPodBack = ValueKey('rider.pod.back');
  static const riderPodClearSignature = ValueKey('rider.pod.clear_signature');
  static const riderPodError = ValueKey('rider.pod.error');
  static const riderPodRetake = ValueKey('rider.pod.retake');
  static const riderPodShortReason = ValueKey('rider.pod.short_reason');
  static const riderProfileCalendarNext = ValueKey(
    'rider.profile.calendar_next',
  );
  static const riderProfileCalendarPrev = ValueKey(
    'rider.profile.calendar_prev',
  );
  static const riderProfileError = ValueKey('rider.profile.error');
  static const termsBack = ValueKey('terms.back');
  static const verifyEmailBack = ValueKey('verify_email.back');

  static ValueKey<String> addressSuggestion(int index) =>
      ValueKey('address.suggestion.$index');

  static ValueKey<String> adminBatchRiderOption(String riderId) =>
      ValueKey('admin.batch.rider_option.$riderId');

  static ValueKey<String> adminBatchStop(String stopId) =>
      ValueKey('admin.batch.stop.$stopId');

  static ValueKey<String> adminBatchStopPick(String stopId) =>
      ValueKey('admin.batch.stop_pick.$stopId');

  static ValueKey<String> adminBatchTarget(String batchId) =>
      ValueKey('admin.batch.target.$batchId');

  static ValueKey<String> adminFlowBatchCard(String batchId) =>
      ValueKey('admin.flow.batch.$batchId');

  static ValueKey<String> adminFlowBatchEdit(String batchId) =>
      ValueKey('admin.flow.batch_edit.$batchId');

  static ValueKey<String> adminFlowBatchPickRider(String batchId) =>
      ValueKey('admin.flow.batch_pick_rider.$batchId');

  static ValueKey<String> adminFlowBatchRemove(String batchId) =>
      ValueKey('admin.flow.batch_remove.$batchId');

  static ValueKey<String> adminFlowRiderOption(String riderId) =>
      ValueKey('admin.flow.rider_option.$riderId');

  static ValueKey<String> adminFlowToggle(String label) =>
      ValueKey('admin.flow.toggle.${label.toLowerCase().replaceAll(' ', '_')}');

  static ValueKey<String> adminHomePendingMember(String memberId) =>
      ValueKey('admin.home.pending_member.$memberId');

  static ValueKey<String> adminInviteFilter(String label) => ValueKey(
    'admin.invite.filter.${label.toLowerCase().replaceAll(' ', '_')}',
  );

  static ValueKey<String> batchConstraintValue(String prefix) =>
      ValueKey('$prefix.value');

  static ValueKey<String> loginDemoChip(String label) =>
      ValueKey('login.demo_chip.${label.toLowerCase().replaceAll(' ', '_')}');

  static ValueKey<String> memberOrderTrack(String orderId) =>
      ValueKey('member.orders.track.$orderId');

  static ValueKey<String> riderBatchCard(String batchId) =>
      ValueKey('rider.home.batch.$batchId');

  static ValueKey<String> riderHistoryCard(String stopId) =>
      ValueKey('rider.history.card.$stopId');

  static ValueKey<String> riderProfileRangeTab(String label) => ValueKey(
    'rider.profile.range.${label.toLowerCase().replaceAll(' ', '_')}',
  );

  static const riderProfileZonesExpand = ValueKey('rider.profile.zones_expand');
  static const riderProfileZonesCollapse = ValueKey(
    'rider.profile.zones_collapse',
  );

  static const adminManageRefresh = ValueKey('admin.manage.refresh');
  static const adminManageError = ValueKey('admin.manage.error');
  static const adminManageBatchesEmpty = ValueKey('admin.manage.batches_empty');
  static const adminManageBatchesLoadMore = ValueKey(
    'admin.manage.batches_load_more',
  );
  static const adminManageMembersEmpty = ValueKey('admin.manage.members_empty');
  static const adminManageRidersEmpty = ValueKey('admin.manage.riders_empty');
  static const adminManageOrdersEmpty = ValueKey('admin.manage.orders_empty');
  static const adminManageOrdersLoadMore = ValueKey(
    'admin.manage.orders_load_more',
  );
  static const adminManageDateClear = ValueKey('admin.manage.date_clear');
  static const adminRidersAdd = ValueKey('admin.riders.add');
  static const adminRiderPasswordCopy = ValueKey('admin.riders.password_copy');
  static const adminRiderPasswordDone = ValueKey('admin.riders.password_done');
  static const adminRiderFormCancel = ValueKey('admin.riders.form_cancel');
  static const adminRiderFormSubmit = ValueKey('admin.riders.form_submit');
  static const adminRidersUnavailable = ValueKey('admin.riders.unavailable');
  static const adminRidersCoverageCheck = ValueKey('admin.riders.coverage_check');
  static const adminRiderFormCoverageRetry = ValueKey(
    'admin.riders.form_coverage_retry',
  );
  static const adminCoverageBack = ValueKey('admin.coverage.back');
  static const adminCoverageSummary = ValueKey('admin.coverage.summary');
  static const adminCoverageRetry = ValueKey('admin.coverage.retry');
  static const adminMemberReviewNow = ValueKey('admin.members.review_now');
  static const adminMemberApproveConfirm = ValueKey(
    'admin.members.approve_confirm',
  );
  static const adminMemberRejectConfirm = ValueKey(
    'admin.members.reject_confirm',
  );
  static const adminMemberReviewPhoto = ValueKey('admin.members.review_photo');
  static const adminMemberReviewClose = ValueKey('admin.members.review_close');
  static const adminRejectReasonOther = ValueKey(
    'admin.members.reject_reason_other',
  );
  static const adminAnalyticsExport = ValueKey('admin.analytics.export');
  static const adminAnalyticsDateRange = ValueKey('admin.analytics.date_range');
  static const adminAnalyticsError = ValueKey('admin.analytics.error');
  static const adminAnalyticsLeaderboardEmpty = ValueKey(
    'admin.analytics.leaderboard_empty',
  );
  static const adminAnalyticsExportClose = ValueKey(
    'admin.analytics.export_close',
  );
  static const adminAnalyticsExportCopy = ValueKey(
    'admin.analytics.export_copy',
  );
  static const adminRiderDetailError = ValueKey('admin.rider_detail.error');

  static ValueKey<String> adminOrderCard(String orderId) =>
      ValueKey('admin.orders.card.$orderId');

  /// Area names hold spaces and slashes, which automation ids should not.
  static String _areaSlug(String area) => area
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');

  static ValueKey<String> adminRiderCoverageArea(String area) =>
      ValueKey('admin.riders.coverage_area.${_areaSlug(area)}');

  static ValueKey<String> adminCoverageArea(String area) =>
      ValueKey('admin.coverage.area.${_areaSlug(area)}');

  static ValueKey<String> adminRiderCard(String riderId) =>
      ValueKey('admin.riders.card.$riderId');

  /// Asserted verbatim by admin_orders_screen_test.dart — keep the string.
  static ValueKey<String> adminRiderMenu(String riderId) =>
      ValueKey('rider-menu-$riderId');

  static ValueKey<String> adminManageDateFilter(String tab) =>
      ValueKey('admin.manage.date_filter.$tab');

  static ValueKey<String> adminRejectReason(String reason) => ValueKey(
    'admin.members.reject_reason.${reason.toLowerCase().replaceAll(' ', '_')}',
  );

  static ValueKey<String> adminAnalyticsRiderRow(String riderProfileId) =>
      ValueKey('admin.analytics.rider.$riderProfileId');

  static const registerPhotoCamera = ValueKey('register.photo_camera');
  static const registerPhotoGallery = ValueKey('register.photo_gallery');
  static const registerPasswordVisibility = ValueKey(
    'register.password_visibility',
  );
  static const registerConfirmVisibility = ValueKey(
    'register.confirm_visibility',
  );
  static const registerPickPhoto = ValueKey('register.pick_photo');
  static const registerRemovePhoto = ValueKey('register.remove_photo');
  static const supportBack = ValueKey('support.back');
  static const supportContactBack = ValueKey('support.contact_back');
  static const notificationsError = ValueKey('notifications.error');
  static const bookingDetailBack = ValueKey('booking.detail.back');
  static const bookingDetailError = ValueKey('booking.detail.error');
  static const bookingDetailNotFound = ValueKey('booking.detail.not_found');
  static const bookingDetailReschedule = ValueKey('booking.detail.reschedule');
  static const bookingDetailContacts = ValueKey('booking.detail.contacts');
  static const bookingReschedulePickup = ValueKey('booking.reschedule.pickup');
  static const bookingRescheduleDelivery = ValueKey(
    'booking.reschedule.delivery',
  );
  static const bookingRescheduleSave = ValueKey('booking.reschedule.save');
  static const bookingRescheduleClose = ValueKey('booking.reschedule.close');
  static const bookingContactsSave = ValueKey('booking.contacts.save');
  static const bookingContactsClose = ValueKey('booking.contacts.close');
  static ValueKey<String> bookingContactName(String leg) =>
      ValueKey('booking.contacts.$leg.name');
  static ValueKey<String> bookingContactNumber(String leg) =>
      ValueKey('booking.contacts.$leg.number');
  static const bookingDetailMapFullscreen = ValueKey(
    'booking.detail.map_fullscreen',
  );
  static const bookingDetailMapOpen = ValueKey('booking.detail.map_open');
  static const bookingDetailMapZoomIn = ValueKey('booking.detail.map_zoom_in');
  static const bookingDetailMapZoomOut = ValueKey(
    'booking.detail.map_zoom_out',
  );
  static const bookingDetailPodOpenMaps = ValueKey(
    'booking.detail.pod_open_maps',
  );
  static const bookingDetailPodOpenLink = ValueKey(
    'booking.detail.pod_open_link',
  );
  static ValueKey<String> bookingDetailRatingStar(int value) =>
      ValueKey('booking.detail.rating_star.$value');
  static const bookingDetailRatingComment = ValueKey(
    'booking.detail.rating_comment',
  );
  static const bookingDetailRatingSubmit = ValueKey(
    'booking.detail.rating_submit',
  );
  static ValueKey<String> bookingDetailPhotoOpen(String slot) =>
      ValueKey('booking.detail.photo_open.$slot');
  static const bookingDetailRatingClose = ValueKey(
    'booking.detail.rating_close',
  );
  static const bookingDetailCallRider = ValueKey('booking.detail.call_rider');
  static const bookingArchiveCard = ValueKey('booking.detail.archive.card');
  static const bookingArchiveUnlock = ValueKey('booking.detail.archive.unlock');
  static const bookingArchiveHide = ValueKey('booking.detail.archive.hide');
  static const bookingArchiveReason = ValueKey('booking.detail.archive.reason');
  static const bookingArchiveCancel = ValueKey('booking.detail.archive.cancel');
  static const bookingArchiveConfirm = ValueKey(
    'booking.detail.archive.confirm',
  );
  static const bookingArchiveHistoryRetry = ValueKey(
    'booking.detail.archive.history_retry',
  );
  static const memberHomeError = ValueKey('member.home.error');
  static const savedAddressesBack = ValueKey('saved_addresses.back');
  static const savedAddressesRetry = ValueKey('saved_addresses.retry');
  static const savedAddressesEmpty = ValueKey('saved_addresses.empty');
  static ValueKey<String> bookingPickAddress(String slot) =>
      ValueKey('booking.pick_address_map.$slot');

  static ValueKey<String> savedAddressEdit(String addressId) =>
      ValueKey('saved_addresses.edit.$addressId');

  static ValueKey<String> savedAddressDelete(String addressId) =>
      ValueKey('saved_addresses.delete.$addressId');

  static ValueKey<String> supportContactRow(String label) =>
      ValueKey('support.contact.${label.toLowerCase().replaceAll(' ', '_')}');

  static const riderExecBack = ValueKey('rider.exec.back');
  static const riderExecError = ValueKey('rider.exec.error');
  static const riderExecNotFound = ValueKey('rider.exec.not_found');
  static const riderExecMapFullscreen = ValueKey('rider.exec.map_fullscreen');
  static const riderExecMapOpen = ValueKey('rider.exec.map_open');
  static const riderExecMapZoomIn = ValueKey('rider.exec.map_zoom_in');
  static const riderExecMapZoomOut = ValueKey('rider.exec.map_zoom_out');

  /// Identifies the contact action for a pickup or delivery.
  static ValueKey<String> riderExecCall(String role) =>
      ValueKey('rider.exec.call.$role');

  /// Identifies the contact action for a pickup or delivery.
  static ValueKey<String> riderExecMessage(String role) =>
      ValueKey('rider.exec.message.$role');
  static const riderRouteBack = ValueKey('rider.route.back');
  static const riderRouteError = ValueKey('rider.route.error');
  static const riderRouteNoRoute = ValueKey('rider.route.no_route');
  static const riderRouteBatchUnavailable = ValueKey(
    'rider.route.batch_unavailable',
  );
  static const riderRouteArrivedAtHub = ValueKey('rider.route.arrived_at_hub');
  static const riderRoutePreviewEmpty = ValueKey('rider.route.preview_empty');
  static const riderRouteStopAction = ValueKey('rider.route.stop_action');

  static ValueKey<String> riderStopInfo(String title) => ValueKey(
    'rider.exec.stop_info.${title.toLowerCase().replaceAll(' ', '_')}',
  );

  static ValueKey<String> navItem(String label) =>
      ValueKey('nav.${label.toLowerCase().replaceAll(' ', '_')}');

  static ValueKey<String> memberOrderItem(String orderId) =>
      ValueKey('member.orders.item.$orderId');

  static ValueKey<String> memberHomeOrderItem(String orderId) =>
      ValueKey('member.home.order.$orderId');

  static ValueKey<String> memberHomeTrackOrder(String orderId) =>
      ValueKey('member.home.track.$orderId');

  static ValueKey<String> notificationItem(String notificationId) =>
      ValueKey('notifications.item.$notificationId');

  static ValueKey<String> riderStopItem(String stopId) =>
      ValueKey('rider.route.stop.$stopId');

  static ValueKey<String> adminPendingApprove(String memberId) =>
      ValueKey('admin.members.approve.$memberId');

  static ValueKey<String> adminPendingReject(String memberId) =>
      ValueKey('admin.members.reject.$memberId');

  static const adminRejectionReasonField = ValueKey(
    'admin.members.rejection.reason',
  );
  static const adminConfirmRejection = ValueKey(
    'admin.members.rejection.confirm',
  );
  static const adminRejectionBack = ValueKey('admin.members.rejection.back');

  static ValueKey<String> adminMemberSuspend(String memberId) =>
      ValueKey('admin.members.suspend.$memberId');

  static ValueKey<String> adminMemberReactivate(String memberId) =>
      ValueKey('admin.members.reactivate.$memberId');

  static ValueKey<String> adminBatchCard(String batchId) =>
      ValueKey('admin.batch.card.$batchId');

  static ValueKey<String> adminBatchAssign(String batchId) =>
      ValueKey('admin.batch.assign.$batchId');

  static ValueKey<String> adminBatchAssignOption(String riderId) =>
      ValueKey('admin.batch.assign.option.$riderId');
}
