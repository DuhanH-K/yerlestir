import 'package:flutter_test/flutter_test.dart';
import 'package:yerlestir/features/gameplay/application/game_session.dart';
import 'package:yerlestir/features/gameplay/domain/puzzle.dart';

void main() {
  test('time attack starts at 90 seconds and expires without a move limit', () {
    final game = GameSession(mode: GameMode.journey, timed: true, seed: 7);
    expect(game.remainingMs, GameSession.timedStartMs);
    expect(game.finished, isFalse);
    game.tickTimed(89 * 1000);
    expect(game.remainingLabel, '00:01');
    game.tickTimed(1000);
    expect(game.remainingMs, 0);
    expect(game.finished, isTrue);
  });

  test(
    'time attack rewarded extension grants exactly one 20 second extension',
    () {
      final game = GameSession(mode: GameMode.journey, timed: true, seed: 8);
      game.tickTimed(GameSession.timedStartMs);
      expect(game.canContinue, isTrue);
      expect(game.continueAfterReward(), isTrue);
      expect(game.remainingMs, 20000);
      expect(game.timedExtended, isTrue);
      expect(game.canContinue, isFalse);
      expect(game.continueAfterReward(), isFalse);
    },
  );

  test('time attack save and restore preserve timer and extension state', () {
    final game = GameSession(mode: GameMode.journey, timed: true, seed: 9);
    game.tickTimed(42000);
    final restored = GameSession.restore(game.toJson());
    expect(restored, isNotNull);
    expect(restored!.timed, isTrue);
    expect(restored.remainingMs, 48000);
    expect(restored.timedRewardUsed, isFalse);
  });
}
