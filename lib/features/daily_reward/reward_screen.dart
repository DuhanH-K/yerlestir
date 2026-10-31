import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/game_ui.dart';
import '../../core/services/feedback_service.dart';
import '../progress/progress.dart';
import '../gameplay/domain/puzzle.dart';
import 'reward_celebration.dart';

class RewardScreen extends ConsumerStatefulWidget {
  const RewardScreen({super.key});
  @override
  ConsumerState<RewardScreen> createState() => _RewardScreenState();
}

class _RewardScreenState extends ConsumerState<RewardScreen> {
  final balanceKey = GlobalKey();
  int? displayedCoins;
  bool claiming = false;
  @override
  Widget build(BuildContext context) {
    final p = ref.watch(progressProvider);
    final claimable = p.canClaim(DateTime.now());
    final activeDay = claimable ? p.rewardDay : (p.rewardDay + 6) % 7;
    return GameShell(
      balanceKey: balanceKey,
      coinsOverride: displayedCoins,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          GameTitle(tr(ref, 'Günlük Ödül', 'Daily Reward'), size: 36),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xff243f6e), Color(0xff101f3b)],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xffdbb65e)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.monetization_on_rounded,
                  size: 76,
                  color: Color(0xffffd45a),
                ),
                const SizedBox(height: 8),
                Text(
                  '+${dailyRewards[activeDay]}',
                  style: const TextStyle(
                    fontSize: 48,
                    color: Color(0xffffd45a),
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  claimable
                      ? tr(
                          ref,
                          'Bugünün altınları seni bekliyor',
                          'Your daily coins are ready',
                        )
                      : tr(
                          ref,
                          'Bugünün hediyesi toplandı',
                          'Today’s gift collected',
                        ),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Container(
                        width: 68,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: i == activeDay
                              ? const Color(0xffffd45a)
                              : const Color(0xff293e60),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: i == activeDay
                                ? Colors.white
                                : Colors.white12,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${tr(ref, 'GÜN', 'DAY')} ${i + 1}',
                              style: TextStyle(
                                fontSize: 9,
                                letterSpacing: 1,
                                color: i == activeDay ? ink : Colors.white60,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Icon(
                              i == activeDay && !claimable
                                  ? Icons.check_circle_rounded
                                  : Icons.monetization_on_rounded,
                              size: 23,
                              color: i == activeDay
                                  ? const Color(0xff80520a)
                                  : const Color(0xffffd45a),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${dailyRewards[i]}',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: i == activeDay ? ink : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlossButton(
            label: claimable
                ? tr(ref, 'Ödülü Al', 'Claim Reward')
                : tr(ref, 'Ödül Alındı', 'Reward Claimed'),
            icon: Icons.card_giftcard_rounded,
            color: green,
            height: 56,
            onTap: claimable && !claiming
                ? () async {
                    setState(() {
                      claiming = true;
                      displayedCoins = p.coins;
                    });
                    final amount = dailyRewards[p.rewardDay];
                    final success = await ref
                        .read(progressProvider.notifier)
                        .claim(DateTime.now());
                    if (success) {
                      ref.read(feedbackProvider).tap(p, clear: true);
                    }
                    if (context.mounted) {
                      if (success) {
                        await showRewardCelebration(
                          context,
                          amount,
                          p.localeCode == 'en',
                        );
                        if (!context.mounted) return;
                        final box =
                            balanceKey.currentContext?.findRenderObject()
                                as RenderBox?;
                        final target = box == null
                            ? const Offset(250, 50)
                            : box.localToGlobal(box.size.center(Offset.zero));
                        await flyCoinsToBalance(context, target);
                        if (!mounted) return;
                        setState(() {
                          displayedCoins = null;
                          claiming = false;
                        });
                      } else {
                        setState(() {
                          displayedCoins = null;
                          claiming = false;
                        });
                        toast(
                          context,
                          success
                              ? '+$amount 🪙'
                              : tr(
                                  ref,
                                  'Yarın tekrar gel!',
                                  'Come back tomorrow!',
                                ),
                        );
                      }
                    }
                  }
                : null,
          ),
          const SizedBox(height: 12),
          CreamPanel(
            padding: const EdgeInsets.all(8),
            child: Text(
              tr(
                ref,
                'Her gün bir ödül. Kaçırdığın günlerde sıran kaybolmaz.',
                'A reward each day. Missing a day keeps your place.',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
