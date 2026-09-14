import 'package:url_launcher/url_launcher.dart';

Future<void> launchEmail(
  String email, {
  String? subject,
  String? body,
}) async {
  final params = <String, String>{};
  if (subject != null) params['subject'] = subject;
  if (body != null) params['body'] = body;
  final uri = Uri(
    scheme: 'mailto',
    path: email,
    queryParameters: params.isEmpty ? null : params,
  );
  try {
    await launchUrl(uri);
  } catch (_) {}
}

Future<void> launchCall(String phone) async {
  final cleaned = phone.replaceAll(RegExp(r'\s'), '');
  final uri = Uri(scheme: 'tel', path: cleaned);
  try {
    await launchUrl(uri);
  } catch (_) {}
}

/// Builds the `sms:` URI that [launchSms] hands to the platform.
///
/// Split out from [launchSms] so the exact URI is testable without a device.
///
/// The body is escaped with [Uri.encodeComponent] rather than passed through
/// `Uri(queryParameters: ...)`. That constructor applies form encoding, which
/// writes a space as `+`; an `sms:` URI is not a form, and RFC 5724 readers
/// take that `+` literally, so the recipient would see
/// `Hi+Ana,+your+parcel...` in the compose box. Percent-escaping keeps spaces
/// as `%20` and survives the round trip intact.
Uri buildSmsUri(String phone, {String? body}) {
  final cleaned = phone.replaceAll(RegExp(r'\s'), '');
  return Uri(
    scheme: 'sms',
    path: cleaned,
    query: body != null ? 'body=${Uri.encodeComponent(body)}' : null,
  );
}

/// Opens the handset's own messaging app on a message the user then sends.
///
/// Returns false when no app on the device could handle the `sms:` URI, so the
/// caller can say so. Nothing is sent on the user's behalf.
Future<bool> launchSms(String phone, {String? body}) async {
  try {
    return await launchUrl(buildSmsUri(phone, body: body));
  } catch (_) {
    return false;
  }
}

Future<void> launchMapsLocation(double lat, double lng) async {
  final uri = Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
  );
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> launchMapsAddress(String address) async {
  final encoded = Uri.encodeQueryComponent(address);
  final uri = Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=$encoded',
  );
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}
