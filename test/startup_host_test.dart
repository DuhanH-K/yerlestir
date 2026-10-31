import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yerlestir/app/block_blast_splash.dart';
import 'package:yerlestir/app/startup_host.dart';
import 'package:yerlestir/features/progress/progress.dart';

void main() {
  testWidgets(
    'first frame animates before preferences complete; saved game loads once',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final pending = Completer<SharedPreferences>();
      var calls = 0;
      await tester.pumpWidget(
        StartupHost(
          startAfterRaster: false,
          loadPreferences: () {
            calls++;
            return pending.future;
          },
        ),
      );
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(calls, 1);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('Oyna'), findsNothing);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await LocalProgressRepository(prefs)
          .save(PlayerProgress(coins: 77, highScore: 900));
      pending.complete(prefs);
      await tester.pumpAndSettle();
      expect(find.text('Oyna'), findsOneWidget);
      expect(find.text('77'), findsOneWidget);
      expect(find.text('900'), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'skipping before preferences finish never creates an empty game',
    (tester) async {
      final pending = Completer<SharedPreferences>();
      await tester.pumpWidget(
        StartupHost(
          startAfterRaster: false,
          loadPreferences: () => pending.future,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('splash-skip')));
      await tester.pump();
      expect(find.text('Oyna'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      SharedPreferences.setMockInitialValues({});
      pending.complete(await SharedPreferences.getInstance());
      await tester.pump();
    },
  );
}
