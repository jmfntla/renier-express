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

  static const loginEmail = ValueKey('login.email');
  static const loginPassword = ValueKey('login.password');
  static const loginSubmit = ValueKey('login.submit');
  static const loginForgotPassword = ValueKey('login.forgot_password');
  static const loginRegisterLink = ValueKey('login.register_link');
  static const accountStatusLogout = ValueKey('account_status.logout');

  static const registerFullName = ValueKey('register.full_name');
  static const registerEmail = ValueKey('register.email');
  static const registerContact = ValueKey('register.contact');
  static const registerPassword = ValueKey('register.password');
  static const registerConfirmPassword = ValueKey('register.confirm_password');
  static const registerTerms = ValueKey('register.terms');
  static const registerSubmit = ValueKey('register.submit');
  static const pendingApprovalHeader = ValueKey('pending.approval.header');
  static const pendingApprovalStatus = ValueKey('pending.approval.status');

  static const memberHomeBookDelivery = ValueKey('member.home.book_delivery');
  static const memberOrdersFilterDelivered = ValueKey(
    'member.orders.filter.delivered',
  );

  static const bookingPickupAddress = ValueKey('booking.pickup_address');
  static const bookingRecipientName = ValueKey('booking.recipient_name');
  static const bookingRecipientContact = ValueKey('booking.recipient_contact');
  static const bookingDropoffAddress = ValueKey('booking.dropoff_address');
  static const bookingItemDescription = ValueKey('booking.item_description');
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

  static const adminGenerateBatches = ValueKey('admin.batches.generate');
  static const adminManageBatchesTab = ValueKey('admin.manage.tab.batches');
  static const adminManageMembersTab = ValueKey('admin.manage.tab.members');
  static const adminManageSearch = ValueKey('admin.manage.search');
  static const notificationsMarkAllRead = ValueKey('notifications.mark_all_read');

  static ValueKey<String> navItem(String label) =>
      ValueKey('nav.${label.toLowerCase().replaceAll(' ', '_')}');

  static ValueKey<String> memberOrderItem(String orderId) =>
      ValueKey('member.orders.item.$orderId');

  static ValueKey<String> notificationItem(String notificationId) =>
      ValueKey('notifications.item.$notificationId');

  static ValueKey<String> riderStopItem(String stopId) =>
      ValueKey('rider.route.stop.$stopId');

  static ValueKey<String> adminPendingApprove(String memberId) =>
      ValueKey('admin.members.approve.$memberId');

  static ValueKey<String> adminPendingReject(String memberId) =>
      ValueKey('admin.members.reject.$memberId');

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
