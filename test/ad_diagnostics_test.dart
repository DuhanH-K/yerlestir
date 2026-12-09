import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart';
import 'package:yerlestir/features/settings/ad_diagnostics_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yerlestir/core/services/ad_diagnostics.dart';
import 'package:yerlestir/core/services/ad_service.dart';

void main() {
  test(
    'Normal entrypoint stays closed even when diagnostic defines are present',
    () {
      expect(AdDiagnostics.enabled, isFalse);
      AdDiagnostics.record('Banner', 'load_start');
      expect(AdDiagnostics.events, isEmpty);
      expect(AdDiagnostics.counts, isEmpty);
    },
  );
  test(
    'Dedicated diagnostic entrypoint requires both distribution defines',
    () {
      const allowed =
          bool.fromEnvironment('AD_DIAGNOSTICS') &&
          String.fromEnvironment('AD_DISTRIBUTION') == 'diagnostic';
      if (!allowed) {
        expect(AdDiagnostics.enableForDiagnosticEntrypoint, throwsStateError);
        expect(AdDiagnostics.enabled, isFalse);
        return;
      }
      AdDiagnostics.enableForDiagnosticEntrypoint();
      expect(AdDiagnostics.enabled, isTrue);
      expect(GameAds.testMode, isTrue);
      expect(GameAds.bannerId, contains('ca-app-pub-3940256099942544/'));
      expect(GameAds.interstitialId, contains('ca-app-pub-3940256099942544/'));
      expect(GameAds.rewardedId, contains('ca-app-pub-3940256099942544/'));
    },
  );
  test('Diagnostic event history is bounded and counters survive trimming', () {
    if (!AdDiagnostics.enabled) return;
    for (var i = 0; i < 100; i++) {
      AdDiagnostics.record('Banner', 'load_start');
    }
    expect(AdDiagnostics.events, hasLength(80));
    expect(AdDiagnostics.counts['Banner/load_start'], 100);
  });

  testWidgets('Production cannot render diagnostic panel', (tester) async {
    if (AdDiagnostics.enabled) return;
    final ads = GameAds(enabled: false)..ready = true;
    await tester.pumpWidget(MaterialApp(home: AdDiagnosticsScreen(ads: ads)));
    expect(find.text('Ad Inspector aç'), findsNothing);
    expect(find.text('Yükle'), findsNothing);
    ads.dispose();
  });
  for (final rewarded in [false, true]) {
    testWidgets(
      'Diagnostic fullscreen reward=$rewarded leaves game cadence unchanged',
      (tester) async {
        if (!AdDiagnostics.enabled) return;
        final calls = <MethodCall>[];
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(instanceManager.channel, (
          call,
        ) async {
          calls.add(call);
          return null;
        });
        final ads = GameAds(enabled: false)..ready = true;
        ads.cadence.rounds = 5;
        final previous = DateTime(2026, 1, 1);
        ads.cadence.lastShown = previous;
        await tester.pumpWidget(
          MaterialApp(home: AdDiagnosticsScreen(ads: ads)),
        );
        await tester.tap(find.text('Yükle').at(rewarded ? 1 : 0));
        await tester.pump();
        final load = calls.singleWhere(
          (c) =>
              c.method == (rewarded ? 'loadRewardedAd' : 'loadInterstitialAd'),
        );
        final ad = instanceManager.adFor((load.arguments as Map)['adId'])!;
        if (ad is RewardedAd) ad.rewardedAdLoadCallback.onAdLoaded(ad);
        if (ad is InterstitialAd) ad.adLoadCallback.onAdLoaded(ad);
        await tester.pump();
        await tester.tap(find.text('Göster').at(rewarded ? 1 : 0));
        await tester.pump();
        if (ad is RewardedAd) {
          ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
          ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'test'));
          ad.onUserEarnedRewardCallback!(ad, RewardItem(1, 'test'));
          ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
        }
        if (ad is InterstitialAd) {
          ad.fullScreenContentCallback!.onAdShowedFullScreenContent!(ad);
          ad.fullScreenContentCallback!.onAdDismissedFullScreenContent!(ad);
        }
        await tester.pump();
        expect(ads.cadence.rounds, 5);
        expect(ads.cadence.lastShown, previous);
        expect(ads.cadence.lastRewardDismissed, isNull);
        expect(ads.showing, isFalse);
        if (rewarded) {
          expect(AdDiagnostics.counts['DiagnosticRewarded/reward_earned'], 1);
        }
        await tester.pumpWidget(const SizedBox());
        ads.dispose();
        messenger.setMockMethodCallHandler(instanceManager.channel, null);
      },
    );
  }

  test(
    'Production-unit diagnostics remains on demo IDs until Inspector succeeds',
    () {
      if (!AdDiagnostics.enabled || !AdDiagnostics.productionUnitsRequested) {
        return;
      }
      expect(AdDiagnostics.deviceId, isNotEmpty);
      expect(AdDiagnostics.useProductionUnits, isFalse);
      expect(AdDiagnostics.inspectorClosed(succeeded: false), isFalse);
      expect(GameAds.testMode, isTrue);
      expect(AdDiagnostics.inspectorClosed(succeeded: true), isTrue);
      expect(GameAds.testMode, isFalse);
      expect(
        GameAds.bannerId,
        anyOf(AdUnitIds.iosBanner, AdUnitIds.androidBanner),
      );
      expect(
        GameAds.interstitialId,
        anyOf(AdUnitIds.iosInterstitial, AdUnitIds.androidInterstitial),
      );
      expect(
        GameAds.rewardedId,
        anyOf(AdUnitIds.iosRewarded, AdUnitIds.androidRewarded),
      );
      AdDiagnostics.inspectorClosed(succeeded: false);
      expect(GameAds.testMode, isTrue);
    },
  );
}
