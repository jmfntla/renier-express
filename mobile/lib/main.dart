import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app.dart';
import 'config/design_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Draw edge to edge on every Android version, with both system bars
  // transparent and their icons dark. From Android 15 the platform forces
  // edge-to-edge regardless, so this only makes explicit what already happens
  // there; below 15 (the SM-A515F test device is on 13) it is what opts in.
  // Either way the layouts inset themselves with SafeArea and AppNavBar adds
  // the bottom inset, so the bars stay readable instead of stacked on the UI.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(appSystemUiOverlayStyle);

  await dotenv.load(fileName: '.env');

  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Keep the app bootable even when Firebase isn't configured.
  }
  runApp(const ProviderScope(child: RenierExpressApp()));
}
