import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/design_tokens.dart';

/// The 6-digit code box shared by password reset, email confirmation and
/// change-email.
///
/// One widget rather than three copies so the three flows behave identically:
/// same keyboard, same paste handling, same "that is not six digits" wording.
/// Codes arrive by mail and get pasted at least as often as typed, so digits
/// are filtered rather than rejected — a pasted "048 213" is still the code.
class VerificationCodeField extends StatelessWidget {
  const VerificationCodeField({
    super.key,
    required this.controller,
    required this.enabled,
    this.fieldKey,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final Key? fieldKey;
  final VoidCallback? onSubmitted;

  static const codeLength = 6;

  /// Shared so callers can validate a code held outside a [Form].
  static String? validate(String? value) {
    final trimmed = (value ?? '').replaceAll(RegExp(r'\s'), '');
    if (trimmed.isEmpty) {
      return 'Enter the code from your email';
    }
    if (trimmed.length != codeLength || int.tryParse(trimmed) == null) {
      return 'The code is $codeLength digits';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      autocorrect: false,
      maxLength: codeLength,
      // Re-runs on every keystroke, so "The code is 6 digits" goes as soon as
      // the sixth digit lands instead of staying red until the next submit
      // (the F38/F30 bug class).
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
        letterSpacing: 8,
        fontWeight: FontWeight.w700,
      ),
      textAlign: TextAlign.center,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onFieldSubmitted: (_) => onSubmitted?.call(),
      validator: validate,
      decoration: InputDecoration(
        hintText: '000000',
        counterText: '',
        hintStyle: Theme.of(context).textTheme.headlineSmall?.copyWith(
          letterSpacing: 8,
          fontWeight: FontWeight.w700,
          color: AppColors.textTertiary,
        ),
      ),
    );
  }
}
