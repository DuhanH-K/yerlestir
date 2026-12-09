import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_diagnostics.dart';
import 'tracking_consent.dart';

// Only main enables native ads; widget tests and web never call platform SDKs.
final adsRuntimeProvider = Provider<bool>((ref) => false);
final adProvider = Provider<GameAds>((ref) {
  final ads = GameAds(enabled: ref.watch(adsRuntimeProvider));
  ref.onDispose(ads.dispose);
  unawaited(ads.initialize());
  return ads;
});

class AdCadence {
  AdCadence(this.startedAt);
  final DateTime startedAt;
  static const minRoundsBeforeInterstitial = 2;
  static const interstitialCooldown = Duration(seconds: 90);
  int rounds = 0;
  DateTime? lastShown;
  DateTime? lastRewardDismissed;
  bool rewardBreakBlocked(DateTime now) =>
      lastRewardDismissed != null &&
      now.difference(lastRewardDismissed!) < const Duration(seconds: 30);
  void completeRound(int moves) {
    if (moves >= 3) rounds++;
  }

  bool eligible(DateTime now) =>
      rounds >= minRoundsBeforeInterstitial &&
      (lastShown == null || now.difference(lastShown!) >= interstitialCooldown);
  void shown(DateTime now) {
    rounds = 0;
    lastShown = now;
  }
}

enum AdPlatform { android, ios }

/// Keeps platform and build-mode ad IDs explicit and testable.
class AdUnitIds {
  static const _unset = '__UNSET__';
  static const _googleTestPublisher = 'ca-app-pub-3940256099942544/';

  static const iosBanner = 'ca-app-pub-4879558726064660/7172448351';
  static const iosInterstitial = 'ca-app-pub-4879558726064660/5643744260';
  static const iosRewarded = 'ca-app-pub-4879558726064660/2850059969';
  static const androidBanner = 'ca-app-pub-4879558726064660/3849898981';
  static const androidInterstitial = 'ca-app-pub-4879558726064660/5504752270';
  static const androidRewarded = 'ca-app-pub-4879558726064660/5103270903';

  static const iosTestBanner = 'ca-app-pub-3940256099942544/2435281174';
  static const iosTestInterstitial = 'ca-app-pub-3940256099942544/4411468910';
  static const iosTestRewarded = 'ca-app-pub-3940256099942544/1712485313';
  static const androidTestBanner = 'ca-app-pub-3940256099942544/9214589741';
  static const androidTestInterstitial =
      'ca-app-pub-3940256099942544/1033173712';
  static const androidTestRewarded = 'ca-app-pub-3940256099942544/5224354917';

  static String banner(AdPlatform platform, {required bool test}) => test
      ? (platform == AdPlatform.ios ? iosTestBanner : androidTestBanner)
      : _production(
          platform == AdPlatform.ios
              ? const String.fromEnvironment(
                  'ADMOB_IOS_BANNER_ID',
                  defaultValue: _unset,
                )
              : const String.fromEnvironment(
                  'ADMOB_BANNER_ID',
                  defaultValue: _unset,
                ),
          platform == AdPlatform.ios ? iosBanner : androidBanner,
          'banner',
        );

  static String interstitial(AdPlatform platform, {required bool test}) => test
      ? (platform == AdPlatform.ios
            ? iosTestInterstitial
            : androidTestInterstitial)
      : _production(
          platform == AdPlatform.ios
              ? const String.fromEnvironment(
                  'ADMOB_IOS_INTERSTITIAL_ID',
                  defaultValue: _unset,
                )
              : const String.fromEnvironment(
                  'ADMOB_INTERSTITIAL_ID',
                  defaultValue: _unset,
                ),
          platform == AdPlatform.ios ? iosInterstitial : androidInterstitial,
          'interstitial',
        );

  static String rewarded(AdPlatform platform, {required bool test}) => test
      ? (platform == AdPlatform.ios ? iosTestRewarded : androidTestRewarded)
      : _production(
          platform == AdPlatform.ios
              ? const String.fromEnvironment(
                  'ADMOB_IOS_REWARDED_ID',
                  defaultValue: _unset,
                )
              : const String.fromEnvironment(
                  'ADMOB_REWARDED_ID',
                  defaultValue: _unset,
                ),
          platform == AdPlatform.ios ? iosRewarded : androidRewarded,
          'rewarded',
        );

  static String _production(String override, String fallback, String format) {
    final value = override == _unset ? fallback : override.trim();
    if (value.isEmpty ||
        value.startsWith(_googleTestPublisher) ||
        value != fallback) {
      throw StateError(
        'Invalid production AdMob $format unit ID for this platform.',
      );
    }
    return value;
  }
}

class AdLoadState {
  bool isLoading = false;
  bool isReady = false;
  bool isShowing = false;

  bool beginLoad() {
    if (isLoading || isReady || isShowing) return false;
    isLoading = true;
    return true;
  }

  void loaded() {
    isLoading = false;
    isReady = true;
  }

  void failed() => isLoading = false;

  void reset() {
    isLoading = false;
    isReady = false;
    isShowing = false;
  }

  bool beginShow() {
    if (!isReady || isShowing) return false;
    isReady = false;
    isShowing = true;
    return true;
  }

  void finished() => isShowing = false;
}

class GameAds extends ChangeNotifier with WidgetsBindingObserver {
  GameAds({required this.enabled}) {
    if (enabled) WidgetsBinding.instance.addObserver(this);
  }
  final bool enabled;
  // Production entrypoint cannot enable demo units through CI flags alone.
  // Diagnostics starts with demo units; real units require Inspector verification.
  static bool get testMode =>
      (AdDiagnostics.enabled && !AdDiagnostics.useProductionUnits) ||
      !AdDiagnostics.enabled &&
          !kReleaseMode &&
          const bool.fromEnvironment('ADS_TEST_MODE', defaultValue: true);
  static bool get isIOS => defaultTargetPlatform == TargetPlatform.iOS;
  static AdPlatform get platform => isIOS ? AdPlatform.ios : AdPlatform.android;
  static String get bannerId => AdUnitIds.banner(platform, test: testMode);
  static String get interstitialId =>
      AdUnitIds.interstitial(platform, test: testMode);
  final cadence = AdCadence(DateTime.now());
  bool ready = false,
      privacyRequired = false,
      _disposed = false,
      _loading = false;
  bool showing = false;
  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;
  Future<void>? _rewardLoad;
  Future<void>? _initialization;
  int _consentGeneration = 0;
  bool _privacyUpdating = false;
  DateTime? _nextInterstitialLoad, _nextRewardLoad;
  DateTime? _interstitialLoadedAt, _rewardedLoadedAt;
  Timer? _rewardRetry, _initializationRetry;
  int _rewardFailures = 0;
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  static const _cacheLifetime = Duration(minutes: 55);
  Duration _backoff(int failures) =>
      Duration(seconds: 30 * (1 << (failures - 1).clamp(0, 2)));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_disposed) {
      if (!ready) {
        unawaited(initialize());
      } else {
        unawaited(preload());
        unawaited(preloadRewarded());
      }
    }
  }

  void _retryReward() {
    if (_disposed) return;
    final delay = _backoff(++_rewardFailures);
    _nextRewardLoad = DateTime.now().add(delay);
    _rewardRetry?.cancel();
    _rewardRetry = Timer(delay, () => unawaited(preloadRewarded()));
  }

  void _retryInterstitial() {
    if (_disposed) return;
    final delay = _backoff(++_failures);
    _nextInterstitialLoad = DateTime.now().add(delay);
    _retry?.cancel();
    _retry = Timer(delay, () => unawaited(preload()));
  }

  final interstitialState = AdLoadState();
  static String get rewardedId => AdUnitIds.rewarded(platform, test: testMode);

  static void log(String format, String event) {
    AdDiagnostics.record(format, event);
    if (kDebugMode) {
      debugPrint(
        '[ADS][${DateTime.now().toUtc().toIso8601String()}][${isIOS ? 'iOS' : 'Android'}][$format] $event',
      );
    }
  }

  static void logLoadError(String format, LoadAdError error) {
    AdDiagnostics.response(format, error.responseInfo);
    log(
      format,
      'load_fail code=${error.code} domain=${error.domain} message=${error.message}',
    );
  }

  Future<void> preloadRewarded() {
    if (_rewarded != null &&
        _rewardedLoadedAt != null &&
        DateTime.now().difference(_rewardedLoadedAt!) >= _cacheLifetime) {
      _rewarded?.dispose();
      _rewarded = null;
    }
    if (!ready ||
        _disposed ||
        !_foreground ||
        _rewarded != null ||
        showing ||
        (_nextRewardLoad != null &&
            DateTime.now().isBefore(_nextRewardLoad!)) ||
        rewardedId.isEmpty) {
      return Future.value();
    }
    if (_rewardLoad != null) return _rewardLoad!;
    final generation = _consentGeneration;
    return _rewardLoad = _loadRewarded().whenComplete(() {
      _rewardLoad = null;
      if (!_disposed && ready && generation != _consentGeneration) {
        unawaited(preloadRewarded());
      }
    });
  }

  Future<void> _loadRewarded() async {
    final generation = _consentGeneration;
    final done = Completer<void>();
    try {
      log('Rewarded', 'load_start');
      await RewardedAd.load(
        adUnitId: rewardedId,
        request: const AdRequest(),
        rewardedAdLoadCallback: RewardedAdLoadCallback(
          onAdLoaded: (ad) {
            if (_disposed || !ready || generation != _consentGeneration) {
              ad.dispose();
            } else {
              _rewarded = ad;
              _rewardedLoadedAt = DateTime.now();
              _rewardFailures = 0;
              _nextRewardLoad = null;
              _rewardRetry?.cancel();
              log('Rewarded', 'load_success');
              AdDiagnostics.response('Rewarded', ad.responseInfo);
            }
            if (!done.isCompleted) done.complete();
          },
          onAdFailedToLoad: (error) {
            logLoadError('Rewarded', error);
            _retryReward();
            if (!done.isCompleted) done.complete();
          },
        ),
      );
      await done.future;
    } catch (error) {
      log('Rewarded', 'load_fail exception=${error.runtimeType}');
      _retryReward();
    }
  }

  Future<bool> showContinueReward() async {
    log('Rewarded', 'show_attempt');
    final before = _showBlockedReason();
    if (before != null) {
      log('Rewarded', 'show_skipped reason=$before');
      return false;
    }
    await preloadRewarded().timeout(
      const Duration(seconds: 10),
      onTimeout: () {},
    );
    // Loading can outlive consent changes, another ad, or backgrounding.
    final after = _showBlockedReason();
    if (after != null) {
      log('Rewarded', 'show_skipped reason=$after');
      return false;
    }
    final ad = _rewarded;
    if (ad == null) {
      log('Rewarded', 'show_skipped reason=not_loaded');
      return false;
    }
    _rewarded = null;
    showing = true;
    var earned = false;
    final done = Completer<bool>();
    void finish() {
      if (done.isCompleted) return;
      ad.dispose();
      showing = false;
      done.complete(earned);
      if (!_disposed) unawaited(preloadRewarded());
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        log('Rewarded', 'ad_showed');
        // Rewarded ads are player-initiated and must not consume an
        // interstitial round or reset its cooldown.
      },
      onAdDismissedFullScreenContent: (_) {
        log('Rewarded', 'ad_dismissed earned=$earned');
        cadence.lastRewardDismissed = DateTime.now();
        finish();
      },
      onAdImpression: (_) => log('Rewarded', 'impression'),
      onAdFailedToShowFullScreenContent: (_, error) {
        log(
          'Rewarded',
          'show_fail code=${error.code} domain=${error.domain} message=${error.message}',
        );
        finish();
      },
    );
    try {
      await ad.show(
        onUserEarnedReward: (_, reward) {
          if (earned || done.isCompleted) return;
          earned = true;
          log('Rewarded', 'reward_earned');
        },
      );
    } catch (error) {
      log('Rewarded', 'show_fail exception=${error.runtimeType}');
      finish();
    }
    return done.future;
  }

  Timer? _retry;
  int _failures = 0;

  Future<void> initialize() {
    if (ready || _disposed || _privacyUpdating) return Future.value();
    return _initialization ??= _initialize().whenComplete(
      () => _initialization = null,
    );
  }

  Future<void> _initialize() async {
    if (!enabled ||
        kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }
    try {
      if (!testMode || AdDiagnostics.enabled) {
        log('UMP', 'consent info update requested');
        final done = Completer<void>();
        ConsentInformation.instance.requestConsentInfoUpdate(
          ConsentRequestParameters(),
          () async {
            try {
              await ConsentForm.loadAndShowConsentFormIfRequired((error) {
                if (error != null) log('UMP', 'form error: ${error.message}');
              });
            } catch (error) {
              log('UMP', 'form exception=${error.runtimeType}');
            } finally {
              if (!done.isCompleted) done.complete();
            }
          },
          (error) {
            log('UMP', 'consent update error: ${error.message}');
            if (!done.isCompleted) done.complete();
          },
        );
        // A consent form may legitimately stay open longer than 20 seconds.
        // Keep the single initialization pending until UMP finishes it.
        await done.future;
        if (_disposed) return;
        final canRequest = await ConsentInformation.instance.canRequestAds();
        if (AdDiagnostics.enabled) {
          AdDiagnostics.ump =
              'status=${await ConsentInformation.instance.getConsentStatus()} canRequestAds=$canRequest';
          AdDiagnostics.att = await TrackingConsent.status();
          AdDiagnostics.changed();
        }
        if (!canRequest) {
          log('UMP', 'canRequestAds=false; ad loading stopped');
          _scheduleInitializationRetry();
          return;
        }
        privacyRequired =
            await ConsentInformation.instance
                .getPrivacyOptionsRequirementStatus() ==
            PrivacyOptionsRequirementStatus.required;
      }
      // UMP can request ATT via its IDFA message. Native fallback requests
      // only notDetermined, after UMP completes and while the app is active.
      if (!testMode || AdDiagnostics.enabled) {
        final att = await TrackingConsent.requestAfterUmp();
        if (AdDiagnostics.enabled) {
          AdDiagnostics.att = att;
          AdDiagnostics.changed();
        }
      }
      if (_disposed) return;
      if (AdDiagnostics.enabled && AdDiagnostics.deviceId.isNotEmpty) {
        await MobileAds.instance.updateRequestConfiguration(
          RequestConfiguration(testDeviceIds: [AdDiagnostics.deviceId]),
        );
        log('SDK', 'test_device_configured');
      }
      final initialization = await MobileAds.instance.initialize();
      if (AdDiagnostics.enabled) {
        AdDiagnostics.adapters = initialization.adapterStatuses.entries
            .map(
              (e) =>
                  '${e.key}: ${e.value.state} latency=${e.value.latency}ms ${e.value.description}',
            )
            .join('\n');
        AdDiagnostics.changed();
      }
      if (_disposed) return;
      ready = true;
      log('SDK', 'initialized once');
      notifyListeners();
      unawaited(preload());
      unawaited(preloadRewarded());
    } catch (error) {
      log('SDK', 'initialization unavailable: $error');
      _scheduleInitializationRetry();
    }
  }

  void _scheduleInitializationRetry() {
    if (_disposed) return;
    _initializationRetry?.cancel();
    _initializationRetry = Timer(const Duration(minutes: 2), () {
      if (_foreground) unawaited(initialize());
    });
  }

  Future<void> preload() async {
    if (_interstitial != null &&
        _interstitialLoadedAt != null &&
        DateTime.now().difference(_interstitialLoadedAt!) >= _cacheLifetime) {
      _interstitial?.dispose();
      _interstitial = null;
      interstitialState.reset();
    }
    if (!ready ||
        !_foreground ||
        showing ||
        _disposed ||
        _loading ||
        _interstitial != null ||
        interstitialId.isEmpty ||
        !interstitialState.beginLoad()) {
      return;
    }
    final now = DateTime.now();
    if (_nextInterstitialLoad != null && now.isBefore(_nextInterstitialLoad!)) {
      interstitialState.failed();
      log('Interstitial', 'load skipped during retry cooldown');
      return;
    }
    _loading = true;
    final generation = _consentGeneration;
    try {
      log('Interstitial', 'load_start');
      await InterstitialAd.load(
        adUnitId: interstitialId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _loading = false;
            if (_disposed || !ready || generation != _consentGeneration) {
              ad.dispose();
              interstitialState.reset();
              if (!_disposed && ready) unawaited(preload());
              return;
            }
            interstitialState.loaded();
            _failures = 0;
            _nextInterstitialLoad = null;
            _retry?.cancel();
            _interstitialLoadedAt = DateTime.now();
            _interstitial = ad;
            log('Interstitial', 'load_success');
            AdDiagnostics.response('Interstitial', ad.responseInfo);
          },
          onAdFailedToLoad: (error) {
            _loading = false;
            interstitialState.failed();
            logLoadError('Interstitial', error);
            _retryInterstitial();
          },
        ),
      );
    } catch (error) {
      _loading = false;
      interstitialState.failed();
      log('Interstitial', 'load_fail exception=${error.runtimeType}');
      _retryInterstitial();
    }
  }

  Future<void> showAtBreak(int moves) async {
    cadence.completeRound(moves);
    log('Interstitial', 'show_attempt moves=$moves rounds=${cadence.rounds}');
    final reason =
        _showBlockedReason() ??
        (cadence.rewardBreakBlocked(DateTime.now())
            ? 'recent_rewarded'
            : moves < 3
            ? 'moves_below_3'
            : cadence.rounds < AdCadence.minRoundsBeforeInterstitial
            ? 'rounds_below_2'
            : !cadence.eligible(DateTime.now())
            ? 'cooldown_90s'
            : null);
    if (reason != null) {
      log('Interstitial', 'show_skipped reason=$reason');
      return;
    }
    if (_interstitialLoadedAt != null &&
        DateTime.now().difference(_interstitialLoadedAt!) >= _cacheLifetime) {
      _interstitial?.dispose();
      _interstitial = null;
      interstitialState.reset();
    }
    final ad = _interstitial;
    if (ad == null) {
      log('Interstitial', 'show_skipped reason=not_loaded');
      unawaited(preload());
      return;
    }
    if (!interstitialState.beginShow()) {
      log('Interstitial', 'show_skipped reason=state_not_ready');
      return;
    }
    _interstitial = null;
    showing = true;
    final done = Completer<void>();
    void finish() {
      if (done.isCompleted) return;
      ad.dispose();
      showing = false;
      interstitialState.finished();
      if (!done.isCompleted) done.complete();
      if (!_disposed) unawaited(preload());
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) {
        log('Interstitial', 'ad_showed');
        cadence.shown(DateTime.now());
      },
      onAdDismissedFullScreenContent: (_) {
        log('Interstitial', 'ad_dismissed');
        finish();
      },
      onAdImpression: (_) => log('Interstitial', 'impression'),
      onAdFailedToShowFullScreenContent: (_, error) {
        log(
          'Interstitial',
          'show_fail code=${error.code} domain=${error.domain} message=${error.message}',
        );
        finish();
      },
    );
    try {
      await ad.show();
      await done.future;
    } catch (error) {
      log('Interstitial', 'show_fail exception=${error.runtimeType}');
      finish();
    }
  }

  String? _showBlockedReason() => _disposed
      ? 'disposed'
      : !ready || _privacyUpdating
      ? 'sdk_or_consent_not_ready'
      : !_foreground
      ? 'app_not_foreground'
      : showing
      ? 'ad_already_showing'
      : null;

  /// Diagnostic-only unit transition after successful Inspector verification.
  /// Discard demo/stale cache and rebuild the visible banner before new requests.
  Future<void> refreshDiagnosticUnits() async {
    if (!AdDiagnostics.enabled || _disposed || showing || !ready) return;
    ready = false;
    _consentGeneration++;
    _retry?.cancel();
    _rewardRetry?.cancel();
    _interstitial?.dispose();
    _interstitial = null;
    _rewarded?.dispose();
    _rewarded = null;
    interstitialState.reset();
    _nextInterstitialLoad = null;
    _nextRewardLoad = null;
    notifyListeners();
    await WidgetsBinding.instance.endOfFrame;
    if (_disposed) return;
    ready = true;
    notifyListeners();
    unawaited(preload());
    unawaited(preloadRewarded());
  }

  Future<void> privacyOptions() async {
    if (!privacyRequired || showing || _privacyUpdating || _disposed) return;
    _privacyUpdating = true;
    ready = false;
    _consentGeneration++;
    _retry?.cancel();
    _rewardRetry?.cancel();
    _rewarded?.dispose();
    _rewarded = null;
    notifyListeners();
    try {
      await ConsentForm.showPrivacyOptionsForm((error) {
        if (error != null) log('UMP', 'privacy form error: ${error.message}');
      });
      if (_disposed) return;
      ready = await ConsentInformation.instance.canRequestAds();
    } finally {
      _privacyUpdating = false;
    }
    if (_disposed) return;
    // Any old request failure backoff belongs to the previous consent epoch.
    _nextInterstitialLoad = null;
    _nextRewardLoad = null;
    if (!_disposed) notifyListeners();
    _interstitial?.dispose();
    _interstitial = null;
    interstitialState.reset();
    if (ready) {
      unawaited(preload());
      unawaited(preloadRewarded());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (enabled) WidgetsBinding.instance.removeObserver(this);
    _retry?.cancel();
    _rewardRetry?.cancel();
    _initializationRetry?.cancel();
    _interstitial?.dispose();
    _rewarded?.dispose();
    interstitialState.reset();
    super.dispose();
  }
}
