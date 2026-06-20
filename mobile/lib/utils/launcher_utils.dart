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

Future<void> launchSms(String phone, {String? body}) async {
  final cleaned = phone.replaceAll(RegExp(r'\s'), '');
  final uri = Uri(
    scheme: 'sms',
    path: cleaned,
    queryParameters: body != null ? {'body': body} : null,
  );
  try {
    await launchUrl(uri);
  } catch (_) {}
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
