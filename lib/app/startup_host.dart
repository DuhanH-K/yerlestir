import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/services/ad_service.dart';
import '../core/widgets/game_ui.dart';
import '../features/progress/progress.dart';
import 'app.dart';
import 'block_blast_splash.dart';

/// First frame does not depend on disk IO. Game providers are created only
/// after the real saved preferences are available, never with empty defaults.
class StartupHost extends StatefulWidget {
  const StartupHost({
    super.key,
    required this.loadPreferences,
    this.startAfterRaster = true,
  });
  final Future<SharedPreferences> Function() loadPreferences;
  final bool startAfterRaster;
  @override
  State<StartupHost> createState() => _StartupHostState();
}

class _StartupHostState extends State<StartupHost> {
  SharedPreferences? preferences;
  bool introDone = false, failed = false;
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final result = await widget.loadPreferences();
      if (mounted) {
        setState(() {
          preferences = result;
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = preferences;
    if (introDone && prefs != null) {
      return ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          initialRouteProvider.overrideWithValue('/'),
          adsRuntimeProvider.overrideWithValue(
            !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS),
          ),
        ],
        child: const YerlestirApp(),
      );
    }
    final english =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'en';
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark),
      home: !introDone
          ? SplashScreen(
              beforeStart: widget.startAfterRaster
                  ? () => WidgetsBinding.instance.waitUntilFirstFrameRasterized
                  : null,
              english: english,
              onFinished: () => setState(() => introDone = true),
            )
          : Scaffold(
              backgroundColor: const Color(0xff0c1931),
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GameTitle('Yerleştir!', size: 55),
                    if (failed)
                      TextButton(
                        onPressed: load,
                        child: Text(
                          english
                              ? 'Retry loading saved game'
                              : 'Kaydı yüklemeyi tekrar dene',
                        ),
                      )
                    else
                      const CircularProgressIndicator(),
                  ],
                ),
              ),
            ),
    );
  }
}
