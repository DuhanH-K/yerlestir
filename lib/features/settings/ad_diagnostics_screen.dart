import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../../core/services/ad_diagnostics.dart';
import '../../core/services/ad_service.dart';
import '../../core/services/tracking_consent.dart';
import '../../core/widgets/ad_banner.dart';

/// Not routed by URL; settings creates this screen only in diagnostics builds.
class AdDiagnosticsScreen extends StatefulWidget {
  const AdDiagnosticsScreen({super.key, required this.ads});
  final GameAds ads;
  @override
  State<AdDiagnosticsScreen> createState() => _AdDiagnosticsScreenState();
}

class _AdDiagnosticsScreenState extends State<AdDiagnosticsScreen> {
  InterstitialAd? _interstitial;
  RewardedAd? _rewarded;
  bool _busy = false, _banner = false;
  int _generation = 0;
  String _notice = '';
  final _loadedAt = <String, DateTime>{};

  Future<void> _refreshConsent() async {
    AdDiagnostics.att = await TrackingConsent.status();
    try {
      AdDiagnostics.ump =
          'status=${await ConsentInformation.instance.getConsentStatus()} '
          'canRequestAds=${await ConsentInformation.instance.canRequestAds()} '
          'privacyOptions=${await ConsentInformation.instance.getPrivacyOptionsRequirementStatus()}';
    } catch (error) {
      AdDiagnostics.ump = 'Kontrol hatası: ${error.runtimeType}';
    }
    AdDiagnostics.changed();
  }

  Future<void> _load(bool reward) async {
    if (!AdDiagnostics.enabled ||
        !widget.ads.ready ||
        _busy ||
        widget.ads.showing) {
      return;
    }
    setState(() => _busy = true);
    final generation = ++_generation;
    final format = reward ? 'DiagnosticRewarded' : 'DiagnosticInterstitial';
    final done = Completer<void>();
    void complete() {
      if (!done.isCompleted) done.complete();
    }

    void loaded(Ad ad) {
      if (!mounted || generation != _generation) {
        ad.dispose();
        complete();
        return;
      }
      if (reward) {
        _rewarded?.dispose();
        _rewarded = ad as RewardedAd;
      } else {
        _interstitial?.dispose();
        _interstitial = ad as InterstitialAd;
      }
      _loadedAt[format] = DateTime.now();
      GameAds.log(format, 'load_success');
      AdDiagnostics.response(format, ad.responseInfo);
      complete();
    }

    void failed(LoadAdError error) {
      if (generation != _generation) return;
      GameAds.logLoadError(format, error);
      complete();
    }

    GameAds.log(format, 'load_start');
    try {
      if (reward) {
        await RewardedAd.load(
          adUnitId: GameAds.rewardedId,
          request: const AdRequest(),
          rewardedAdLoadCallback: RewardedAdLoadCallback(
            onAdLoaded: loaded,
            onAdFailedToLoad: failed,
          ),
        );
      } else {
        await InterstitialAd.load(
          adUnitId: GameAds.interstitialId,
          request: const AdRequest(),
          adLoadCallback: InterstitialAdLoadCallback(
            onAdLoaded: loaded,
            onAdFailedToLoad: failed,
          ),
        );
      }
      await done.future.timeout(const Duration(seconds: 20));
    } catch (error) {
      _generation++;
      GameAds.log(format, 'load_fail exception=${error.runtimeType}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _show(bool reward) async {
    if (!AdDiagnostics.enabled) return;
    final format = reward ? 'DiagnosticRewarded' : 'DiagnosticInterstitial';
    GameAds.log(format, 'show_attempt');
    final state = WidgetsBinding.instance.lifecycleState;
    final ad = reward ? _rewarded : _interstitial;
    final age = _loadedAt[format];
    final reason = !widget.ads.ready
        ? 'sdk_or_consent_not_ready'
        : _busy || widget.ads.showing
        ? 'ad_already_showing'
        : state != null && state != AppLifecycleState.resumed
        ? 'app_not_foreground'
        : ad == null
        ? 'not_loaded'
        : age == null ||
              DateTime.now().difference(age) >= const Duration(minutes: 55)
        ? 'expired'
        : null;
    if (reason != null) {
      GameAds.log(format, 'show_skipped reason=$reason');
      return;
    }
    if (reward) {
      _rewarded = null;
    } else {
      _interstitial = null;
    }
    setState(() => _busy = true);
    widget.ads.showing = true;
    final done = Completer<void>();
    var earned = false;
    void finish() {
      if (done.isCompleted) return;
      ad!.dispose();
      widget.ads.showing = false;
      done.complete();
    }

    FullScreenContentCallback<T>
    callbacks<T extends Ad>() => FullScreenContentCallback<T>(
      onAdShowedFullScreenContent: (_) => GameAds.log(format, 'ad_showed'),
      onAdImpression: (_) => GameAds.log(format, 'impression'),
      onAdDismissedFullScreenContent: (_) {
        GameAds.log(format, 'ad_dismissed earned=$earned');
        finish();
      },
      onAdFailedToShowFullScreenContent: (_, error) {
        GameAds.log(
          format,
          'show_fail code=${error.code} domain=${error.domain} message=${error.message}',
        );
        finish();
      },
    );
    try {
      if (ad is RewardedAd) {
        ad.fullScreenContentCallback = callbacks<RewardedAd>();
        await ad.show(
          onUserEarnedReward: (_, reward) {
            if (earned || done.isCompleted) return;
            earned = true;
            GameAds.log(format, 'reward_earned diagnostic_only=true');
          },
        );
      } else if (ad is InterstitialAd) {
        ad.fullScreenContentCallback = callbacks<InterstitialAd>();
        await ad.show();
      }
      await done.future;
    } catch (error) {
      GameAds.log(format, 'show_fail exception=${error.runtimeType}');
      finish();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _notice = reward
              ? 'Test ödülü: $earned. Oyun bakiyesi/kaydı değişmedi.'
              : 'Test tamamlandı.';
        });
      }
    }
  }

  Future<void> _inspector() async {
    if (!AdDiagnostics.enabled ||
        !widget.ads.ready ||
        _busy ||
        widget.ads.showing) {
      return;
    }
    setState(() => _busy = true);
    try {
      MobileAds.instance.openAdInspector((error) {
        final before = AdDiagnostics.useProductionUnits;
        AdDiagnostics.inspectorClosed(succeeded: error == null);
        if (before != AdDiagnostics.useProductionUnits) {
          _generation++;
          _interstitial?.dispose();
          _interstitial = null;
          _rewarded?.dispose();
          _rewarded = null;
          unawaited(widget.ads.refreshDiagnosticUnits());
        }
        GameAds.log(
          'Inspector',
          error == null
              ? 'closed'
              : 'show_fail code=${error.code} domain=${error.domain} message=${error.message}',
        );
        if (mounted) setState(() => _busy = false);
      });
    } catch (error) {
      GameAds.log('Inspector', 'show_fail exception=${error.runtimeType}');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _generation++;
    _interstitial?.dispose();
    _rewarded?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AdDiagnostics.enabled) return const SizedBox.shrink();
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Reklam tanılama • TEST')),
        bottomNavigationBar: _banner ? const GameBanner() : null,
        body: ListenableBuilder(
          listenable: Listenable.merge([AdDiagnostics.revision, widget.ads]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Varsayılan Google demo reklamları. Gerçek birimler yalnız SDK test cihazında başarılı Inspector doğrulamasından sonra açılır. Test ödülleri oyuna verilmez. '
                'Manuel testler oyun reklam sıklığı sayaçlarından ayrıdır.',
              ),
              Text(
                'SDK hazır: ${widget.ads.ready}\nSDK cihaz hash tanımlı: ${AdDiagnostics.deviceId.isNotEmpty}',
              ),
              Text('ATT: ${AdDiagnostics.att}\nUMP: ${AdDiagnostics.ump}'),
              TextButton(
                onPressed: _busy ? null : _refreshConsent,
                child: const Text('İzin durumlarını yenile'),
              ),
              FilledButton(
                onPressed: widget.ads.ready && !_busy ? _inspector : null,
                child: const Text('Ad Inspector aç'),
              ),
              Text(
                AdDiagnostics.useProductionUnits
                    ? 'Kimlik modu: üretim birimleri / SDK test cihazı'
                    : 'Kimlik modu: Google demo birimleri',
              ),
              SwitchListTile(
                title: const Text('Banner testi'),
                value: _banner,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _banner = value),
              ),
              for (final reward in [false, true]) ...[
                Text(
                  reward
                      ? 'Rewarded (test ödülü)'
                      : 'Interstitial (manuel test)',
                ),
                Wrap(
                  spacing: 12,
                  children: [
                    OutlinedButton(
                      onPressed: !_busy && widget.ads.ready
                          ? () => _load(reward)
                          : null,
                      child: const Text('Yükle'),
                    ),
                    OutlinedButton(
                      onPressed: !_busy ? () => _show(reward) : null,
                      child: const Text('Göster'),
                    ),
                  ],
                ),
              ],
              if (_busy) const LinearProgressIndicator(),
              Text(_notice),
              const Divider(),
              const Text(
                'Oturum sayaçları: load_start=istek, load_success=başarılı, '
                'load_fail=hata, ad_showed=açılış, impression=gösterim bildirimi.',
              ),
              SelectableText(
                AdDiagnostics.counts.entries
                    .map((e) => '${e.key}: ${e.value}')
                    .join('\n'),
              ),
              const ExpansionTile(
                title: Text('Adapter durumları'),
                children: [_Adapters()],
              ),
              for (final entry in AdDiagnostics.responses.entries)
                ExpansionTile(
                  title: Text('ResponseInfo • ${entry.key}'),
                  children: [SelectableText(entry.value)],
                ),
              const Text(
                'Son 80 olay (bellekte; diske veya sunucuya gönderilmez)',
              ),
              SelectableText(AdDiagnostics.events.join('\n\n')),
            ],
          ),
        ),
      ),
    );
  }
}

class _Adapters extends StatelessWidget {
  const _Adapters();
  @override
  Widget build(BuildContext context) => SelectableText(AdDiagnostics.adapters);
}
