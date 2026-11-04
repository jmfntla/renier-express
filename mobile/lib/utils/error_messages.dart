import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/developer_mode_provider.dart';
import 'api_exception.dart';

const String _defaultFallback = 'Something went wrong. Please try again.';

/// Substrings that indicate a raw/technical message leaked through. When any of
/// these appear (and we are not in developer mode) we replace the text with the
/// fallback instead of showing internals to the user.
const List<String> _leakySignals = [
  'http://',
  'https://',
  'socketexception',
  'handshakeexception',
  'dioexception',
  'dioerror',
  'supabase',
  'postgres',
  'port 3000',
  'connection refused',
  'connection reset',
  'failed host lookup',
  'os error',
  'errno',
  'stack trace',
  'null check operator',
  'type \'',
  'is not a subtype',
  'rangeerror',
  'formatexception',
  'nosuchmethod',
  'unhandled exception',
  "instance of '",
  'request failed (',
];

/// Converts any thrown [error] into a message suitable for display.
///
/// In developer mode the most technical detail available is returned so bugs
/// can be diagnosed. Otherwise a friendly, user-safe message is returned:
/// [ApiException.userMessage] when available, a fallback for known technical
/// leaks, or [fallback].
String friendlyError(Object? error, {required bool devMode, String? fallback}) {
  final resolvedFallback = fallback ?? _defaultFallback;

  if (error is ApiException) {
    if (devMode) {
      return error.developerMessage ?? error.userMessage;
    }
    return error.userMessage.trim().isEmpty ||
            _looksTechnical(error.userMessage)
        ? resolvedFallback
        : error.userMessage;
  }

  final raw = _stripException(error?.toString() ?? '');

  if (devMode) {
    return raw.isEmpty ? resolvedFallback : raw;
  }

  if (error is TimeoutException) {
    return 'This is taking longer than expected. Please try again.';
  }

  // Check the unstripped text so 'FormatException: ...' is still caught.
  if (raw.isEmpty || _looksTechnical(error?.toString() ?? '')) {
    return resolvedFallback;
  }

  return _stripErrorPrefix(raw);
}

/// Convenience wrapper for widgets: resolves the current developer-mode state
/// from [ref] and returns the appropriate message for [error].
String describeError(WidgetRef ref, Object? error, {String? fallback}) {
  return friendlyError(
    error,
    devMode: ref.read(effectiveDeveloperModeProvider),
    fallback: fallback,
  );
}

String _stripException(String value) {
  return value.replaceFirst(RegExp(r'^[A-Za-z]*Exception:\s*'), '').trim();
}

/// StateError/ArgumentError carry deliberate user-facing text in this app
/// ("Your session has expired..."), so outside developer mode their prefix is
/// dropped and the message shown.
String _stripErrorPrefix(String value) {
  return value
      .replaceFirst(RegExp(r'^(?:Bad state|Invalid argument\(s\)):\s*'), '')
      .trim();
}

bool _looksTechnical(String value) {
  final lower = value.toLowerCase();
  return _leakySignals.any(lower.contains);
}
