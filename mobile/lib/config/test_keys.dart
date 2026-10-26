import 'package:flutter/widgets.dart';

class TestKeys {
  const TestKeys._();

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
