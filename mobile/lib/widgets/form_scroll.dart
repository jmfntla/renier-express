import 'package:flutter/material.dart';

/// Reveal the first invalid mounted field after validation has laid out errors.
void scrollToFirstFormError(BuildContext? formContext) {
  if (formContext == null) return;

  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!formContext.mounted) return;
    final field = _firstInvalidField(formContext as Element);
    if (field == null) return;

    Scrollable.ensureVisible(
      field,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      // Put the field near the top of the usable viewport, with room for its
      // wrapped error above the bottom edge and an open keyboard.
      alignment: 0.15,
    );
  });
}

// Tree order follows the form's visual reading order, unlike registration
// order, which can change as fields rebuild. Only invalid FormFields qualify;
// this also includes custom address fields, not just TextFormFields.
bool _isInvalidFormField(Element element) =>
    element is StatefulElement &&
    element.state is FormFieldState &&
    (element.state as FormFieldState).hasError;

Element? _firstInvalidField(Element element) {
  if (_isInvalidFormField(element)) return element;
  Element? first;
  element.visitChildren((child) {
    first ??= _firstInvalidField(child);
  });
  return first;
}
