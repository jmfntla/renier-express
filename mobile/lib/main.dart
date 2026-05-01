import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config/runtime_env.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  final supabaseUrl = RuntimeEnv.supabaseUrl;
  final supabaseAnonKey = RuntimeEnv.supabaseAnonKey;
  if (supabaseUrl != null &&
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey != null &&
      supabaseAnonKey.isNotEmpty) {
    try {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    } catch (_) {
      // Keep the app bootable if Supabase init fails (e.g. offline in dev).
    }
  }

  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Keep the thin-slice app bootable even when Firebase isn't configured.
  }
  runApp(const ProviderScope(child: RenierExpressApp()));
}
