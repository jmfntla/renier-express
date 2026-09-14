/// The prefilled text a rider sends from the delivery execution screen.
///
/// Lifted out of `_StopInfoCard` so the wording can be checked without
/// standing up the screen. The rider taps "Message", their own SMS app opens
/// on this text, and they send it by hand — nothing here is dispatched by the
/// server.
String buildRiderSmsBody({
  required String title,
  required String personName,
  required String riderName,
  required String referenceCode,
  required String address,
  String? senderName,
  double? codAmount,
}) {
  if (title == 'Pickup') {
    return 'Hi $personName! I\'m $riderName, your Renier Express rider. '
        'I\'m on my way to pick up parcel $referenceCode at $address. '
        'Please have it ready. Thank you! – Renier Express';
  }
  final cod = codAmount != null && codAmount > 0
      ? ' Please prepare PHP ${codAmount.toStringAsFixed(2)} for cash on delivery.'
      : '';
  final from = senderName != null ? ' from $senderName' : '';
  return 'Hi $personName! I\'m $riderName, your Renier Express rider. '
      'Your parcel $referenceCode$from is on its way to you.$cod '
      'Please be available to receive your package. Thank you! – Renier Express';
}
