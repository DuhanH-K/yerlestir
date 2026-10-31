import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:yerlestir/features/gameplay/domain/puzzle.dart';
import 'package:yerlestir/features/gameplay/domain/piece_dealer.dart';
import 'package:yerlestir/features/gameplay/application/game_session.dart';

void main() {
  test(
    'reference catalog has exactly 29 unique shapes and migrates old trays',
    () {
      expect(activeShapes.length, 29);
      final geometries = activeShapes
          .map((s) => s.cells.map((c) => '${c.row},${c.col}').toList()..sort())
          .map((c) => c.join(';'))
          .toSet();
      expect(geometries.length, 29);
      final game = GameSession(mode: GameMode.classic, seed: 42);
      game.score = 1234;
      game.pieces[0] = shapes.firstWhere((s) => s.id == 'plus');
      final restored = GameSession.restore(game.toJson())!;
      expect(restored.score, game.score);
      expect(restored.board, game.board);
      expect(
        restored.pieces.whereType<BlockShape>().every(
          (s) => activeShapeIds.contains(s.id),
        ),
        isTrue,
      );
    },
  );
  final service = PuzzleService();
  test(
    'every difficulty has a legal complete plan including intermediate clears',
    () {
      var setupDeals = 0;
      for (var difficulty = 0; difficulty <= 5; difficulty++) {
        for (var seed = 0; seed < 40; seed++) {
          final random = Random(seed);
          final board = service
              .clearLines(
                List.generate(
                  64,
                  (_) => random.nextDouble() < .35 + (seed % 4) * .15 ? 1 : 0,
                ),
              )
              .board;
          final snapshot = List<int>.of(board);
          final deal = PieceDealer().deal(board, difficulty, random);
          expect(board, snapshot);
          expect(deal.solution.length, 3);
          expect(deal.solution.map((m) => m.slot).toSet().length, 3);
          var replay = List<int>.of(board);
          for (final move in deal.solution) {
            final shape = deal.pieces[move.slot];
            expect(
              service.canPlace(replay, shape, move.row, move.col),
              isTrue,
              reason: 'difficulty $difficulty seed $seed',
            );
            replay = service
                .clearLines(service.place(replay, shape, move.row, move.col))
                .board;
          }
          if (deal.pieces.any((p) => service.firstMove(board, p) == null)) {
            setupDeals++;
          }
        }
      }
      expect(
        setupDeals,
        equals(0),
        reason: 'Every new piece must fit before any setup move',
      );
    },
  );

  test('every difficulty uses only the approved reference pieces', () {
    final ids = <String>{};
    for (var difficulty = 0; difficulty <= 5; difficulty++) {
      for (var seed = 0; seed < 30; seed++) {
        final deal = PieceDealer().deal(
          List.filled(64, 0),
          difficulty,
          Random(seed),
        );
        expect(deal.pieces.every((s) => activeShapeIds.contains(s.id)), isTrue);
        ids.addAll(deal.pieces.map((s) => s.id));
      }
    }
    expect(ids.length, greaterThan(4));
  });

  test('difficulty grows gradually and survives a saved session', () {
    final game = GameSession(mode: GameMode.classic, seed: 32);
    expect(game.difficulty, 0);
    game.moves = 24;
    expect(game.difficulty, 2);
    game.moves = 60;
    expect(game.difficulty, 5);
    final restored = GameSession.restore(game.toJson())!;
    game.refill();
    restored.refill();
    expect(restored.difficulty, 5);
    expect(restored.pieces.map((p) => p!.id), game.pieces.map((p) => p!.id));
  });
}
