import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'core/widgets/error_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Catch Flutter framework/build/layout errors gracefully instead of showing red crash screens.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    debugPrint('[VRTravels FlutterError] ${details.exceptionAsString()}');
  };

  // Catch uncaught async/platform errors so the app stays alive cleanly.
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('[VRTravels Uncaught] $error');
    return true;
  };

  // Replace Flutter's default red error box with the branded VR Travels Error Page.
  ErrorWidget.builder = AppErrorScaffold.fromFlutterError;

  runApp(const ProviderScope(child: VRTravelsApp()));
}
