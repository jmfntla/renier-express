/// Peso amount with two decimals, as shown on fee and collection lines.
String formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';

/// Monogram for an avatar: first and last initial, one initial for a single
/// name, and `?` when the name is blank.
String nameInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) {
    return '?';
  }
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}
