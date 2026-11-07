import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/test_keys.dart';
import 'app_ui.dart';

class ReferenceCode extends StatelessWidget {
  const ReferenceCode({
    super.key,
    required this.code,
    this.style,
    this.copyKey,
  });

  final String code;
  final TextStyle? style;
  final Key? copyKey;

  @override
  Widget build(BuildContext context) {
    if (code.trim().isEmpty) return const SizedBox.shrink();
    final button = IconButton(
      key: copyKey,
      icon: const Icon(Icons.copy_rounded),
      tooltip: 'Copy reference',
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        minimumSize: const Size(40, 40),
        maximumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
      ),
      onPressed: () async {
        try {
          await Clipboard.setData(ClipboardData(text: code));
        } catch (_) {
          if (context.mounted) {
            showErrorSnackBar(context, 'Could not copy the reference.');
          }
          return;
        }
        if (context.mounted) showSuccessSnackBar(context, 'Reference copied');
      },
    );
    return Row(
      mainAxisSize: MainAxisSize.max,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              code,
              style: style,
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ),
        if (copyKey != null)
          TestKeys.semantics(
            copyKey!,
            SizedBox.square(dimension: 40, child: button),
          )
        else
          SizedBox.square(dimension: 40, child: button),
      ],
    );
  }
}
