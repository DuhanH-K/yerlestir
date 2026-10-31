import 'package:flutter_test/flutter_test.dart';
import 'package:yerlestir/features/gameplay/application/game_session.dart';
import 'package:yerlestir/features/gameplay/domain/puzzle.dart';

void main() {
  test(
    'blocked rescue preserves time and separate extension after restore',
    () {
      final game = GameSession(mode: GameMode.journey, timed: true, seed: 7);
      game.remainingMs = 45000;
      game.score = 1234;
      game.board = List.filled(64, 1);
      expect(game.continueAfterReward(), isTrue);
      expect(game.remainingMs, 45000);
      expect(game.score, 1234);
      expect(game.board.sublist(40), everyElement(0));
      expect(game.timedRewardUsed, isFalse);
      expect(game.stalled, isFalse);
      final restored = GameSession.restore(game.toJson())!;
      restored.remainingMs = 0;
      final board = List<int>.of(restored.board);
      expect(restored.continueAfterReward(), isTrue);
      expect(restored.remainingMs, 20000);
      expect(restored.board, board);
      restored.remainingMs = 0;
      expect(restored.continueAfterReward(), isFalse);
    },
  );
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
