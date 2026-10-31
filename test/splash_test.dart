import 'dart:async';

import 'package:yerlestir/features/gameplay/application/game_session.dart';
import 'package:yerlestir/features/gameplay/domain/puzzle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yerlestir/app/app.dart';
import 'package:yerlestir/app/block_blast_splash.dart';
import 'package:yerlestir/features/progress/progress.dart';

void main() {
  Future<ProviderContainer> launch(
    WidgetTester tester, {
    bool reduced = false,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [preferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(c.dispose);
    await c
        .read(progressProvider.notifier)
        .saveSession(GameSession(mode: GameMode.classic, seed: 22));
    await c.read(progressProvider.notifier).change({
      'coins': 75,
      'highScore': 4321,
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            disableAnimations: reduced,
          ),
          child: const YerlestirApp(),
        ),
      ),
    );
    await tester.pump();
    return c;
  }

  testWidgets('intro duration starts after the first visible frame signal', (
    tester,
  ) async {
    final firstFrame = Completer<void>();
    var finishes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SplashScreen(
          beforeStart: () => firstFrame.future,
          onFinished: () => finishes++,
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(finishes, 0);
    firstFrame.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(finishes, 0);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(finishes, 1);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'startup finishes once, preserves records, and does not replay on resume',
    (tester) async {
      final c = await launch(tester);
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Oyna'), findsOneWidget);
      expect(c.read(progressProvider).sessions['classic']['seed'], 22);
      expect(c.read(progressProvider).coins, 75);
      expect(c.read(progressProvider).highScore, 4321);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('skip at completion boundary and repeated tap navigate safely', (
    tester,
  ) async {
    await launch(tester);
    await tester.pump(const Duration(milliseconds: 2450));
    final button = tester.widget<TextButton>(
      find.byKey(const ValueKey('splash-skip')),
    );
    button.onPressed!();
    button.onPressed!();
    await tester.pumpAndSettle();
    expect(find.text('Oyna'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion reaches menu without the long particle intro', (
    tester,
  ) async {
    await launch(tester, reduced: true);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(SplashScreen), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Oyna'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
