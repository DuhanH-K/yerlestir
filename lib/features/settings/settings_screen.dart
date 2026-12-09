import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/game_ui.dart';
import '../../core/services/ad_service.dart';
import '../../core/services/feedback_service.dart';
import '../progress/progress.dart';
import 'parental_gate.dart';
import '../../core/services/ad_diagnostics.dart';
import 'ad_diagnostics_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(progressProvider);
    final controller = ref.read(progressProvider.notifier);
    Widget toggle(
      IconData icon,
      String label,
      bool value,
      ValueChanged<bool> change,
    ) => SwitchListTile.adaptive(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      secondary: Icon(icon, color: ink, size: 22),
      title: Text(
        label,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      value: value,
      onChanged: change,
    );
    return GameShell(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GameTitle(tr(ref, 'Ayarlar', 'Settings'), size: 28),
          if (AdDiagnostics.enabled)
            ListTile(
              leading: const Icon(Icons.science_outlined),
              title: const Text('Reklam tanılama • TEST'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      AdDiagnosticsScreen(ads: ref.read(adProvider)),
                ),
              ),
            ),
          const SizedBox(height: 16),
          CreamPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                toggle(
                  Icons.volume_up_rounded,
                  tr(ref, 'Ses', 'Sound'),
                  p.soundEnabled,
                  (v) => controller.change({'soundEnabled': v}),
                ),
                toggle(
                  Icons.music_note_rounded,
                  tr(ref, 'Müzik', 'Music'),
                  p.musicEnabled,
                  (v) {
                    controller.change({'musicEnabled': v});
                    ref.read(feedbackProvider).music(v);
                  },
                ),
                toggle(
                  Icons.vibration_rounded,
                  tr(ref, 'Titreşim', 'Haptics'),
                  p.hapticsEnabled,
                  (v) => controller.change({'hapticsEnabled': v}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'tr', label: Text('🇹🇷 Türkçe')),
              ButtonSegment(value: 'en', label: Text('🇬🇧 English')),
            ],
            selected: {p.localeCode},
            onSelectionChanged: (v) =>
                controller.change({'localeCode': v.first}),
          ),
          const SizedBox(height: 14),
          CreamPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.help_outline_rounded),
                  title: Text(tr(ref, 'Nasıl oynanır?', 'How to play?')),
                  onTap: () => _info(
                    context,
                    tr(ref, 'Nasıl oynanır?', 'How to play?'),
                    tr(
                      ref,
                      'Parçaları tahtaya sürükle. Dolu satır ve sütunları temizle. İpucu işaretli parçanın yerini gösterir; parçayı koyduktan sonra yeniden kullanılabilir.',
                      'Drag pieces onto the board and clear full rows or columns. Place the highlighted hint piece before requesting another hint.',
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: ref.watch(adProvider),
                  builder: (_, child) => ref.read(adProvider).privacyRequired
                      ? ListTile(
                          dense: true,
                          leading: const Icon(Icons.privacy_tip_outlined),
                          title: Text(
                            tr(ref, 'Reklam tercihleri', 'Ad privacy choices'),
                          ),
                          onTap: () => ref.read(adProvider).privacyOptions(),
                        )
                      : const SizedBox.shrink(),
                ),
                ExpansionTile(
                  title: Text(
                    tr(ref, 'Diğer seçenekler', 'More options'),
                    style: const TextStyle(fontSize: 14),
                  ),
                  children: [
                    ListTile(
                      dense: true,
                      title: Text(tr(ref, 'Gizlilik', 'Privacy')),
                      onTap: () => _info(
                        context,
                        tr(ref, 'Gizlilik', 'Privacy'),
                        tr(
                          ref,
                          'Oyun kayıtları cihazında saklanır. Google AdMob cihaz, IP adresi ve reklam etkileşimlerini işleyebilir. Uygulama verilerini silmek ilerlemeyi kaldırır.',
                          'Progress is stored on this device. Google AdMob may process device, IP address and ad interaction data. Clearing app data removes progress.',
                        ),
                      ),
                    ),
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.restart_alt_rounded,
                        color: coral,
                      ),
                      title: Text(
                        tr(ref, 'İlerlemeyi sıfırla', 'Reset progress'),
                      ),
                      onTap: () async {
                        if (!await parentalGate(
                              context,
                              english: p.localeCode == 'en',
                            ) ||
                            !context.mounted) {
                          return;
                        }
                        final reset = await showDialog<bool>(
                          context: context,
                          builder: (d) => AlertDialog(
                            title: Text(
                              tr(
                                ref,
                                'İlerleme silinsin mi?',
                                'Delete progress?',
                              ),
                            ),
                            content: Text(
                              tr(
                                ref,
                                'Skorlar, altınlar ve kayıtlı oyunlar silinecek.',
                                'Scores, coins and saved games will be deleted.',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(d, false),
                                child: Text(tr(ref, 'Vazgeç', 'Cancel')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(d, true),
                                child: Text(tr(ref, 'Sıfırla', 'Reset')),
                              ),
                            ],
                          ),
                        );
                        if (reset == true) {
                          await controller.reset();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _info(BuildContext context, String title, String text) =>
      showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('OK'),
            ),
          ],
        ),
      );
}
