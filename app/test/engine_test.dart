import 'package:flutter_test/flutter_test.dart';
import 'package:onelinebrain/core/engine/puzzle.dart';

void main() {
  test('generated puzzles are solvable and hints follow a solution', () {
    for (var seed = 1; seed < 40; seed++) {
      final p = PuzzleGenerator.generate(seed: seed, difficulty: seed * 120);
      expect(p.validate(p.solution), isNull);
      expect(p.hintNext([]), isNotNull);
      expect(p.solveFrom([]), isNotNull);
    }
  });

  test('validator rejects bad routes', () {
    final p = Puzzle(id: 't', level: 1, world: 1, seed: 0, rows: 1, cols: 3,
        nodes: const [GridPoint(0, 0), GridPoint(1, 0), GridPoint(2, 0)], edges: [[0, 1], [1, 2]]);
    expect(p.validate([0, 1, 2]), isNull);
    expect(p.validate([0, 2, 1]), isNotNull);
    expect(p.validate([0, 1]), isNotNull);
  });
}
