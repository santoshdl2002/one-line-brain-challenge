// Pure Dart puzzle engine: no Flutter imports, unit-testable without rendering.
//
// Ruleset `visit_all_once` v1: one continuous stroke visiting every node exactly
// once along permitted edges (Hamiltonian path), honouring optional start/end lists.
import 'dart:math';

class GridPoint {
  final int x;
  final int y;
  const GridPoint(this.x, this.y);
  @override
  bool operator ==(Object other) => other is GridPoint && other.x == x && other.y == y;
  @override
  int get hashCode => x * 1000 + y;
}

class Puzzle {
  final String id;
  final int level;
  final int world;
  final int seed;
  final int rows;
  final int cols;
  final List<GridPoint> nodes;
  final List<List<int>> edges;
  final List<int> start;
  final List<int> end;
  final List<int> solution; // may be empty (e.g. server daily puzzles)
  final String difficulty;
  late final List<Set<int>> adj;

  Puzzle({
    required this.id,
    required this.level,
    required this.world,
    required this.seed,
    required this.rows,
    required this.cols,
    required this.nodes,
    required this.edges,
    this.start = const [],
    this.end = const [],
    this.solution = const [],
    this.difficulty = '',
  }) {
    adj = List.generate(nodes.length, (_) => <int>{});
    for (final e in edges) {
      adj[e[0]].add(e[1]);
      adj[e[1]].add(e[0]);
    }
  }

  factory Puzzle.fromJson(Map<String, dynamic> j) {
    List<int> ints(dynamic v) => (v as List? ?? const []).map((e) => (e as num).toInt()).toList();
    return Puzzle(
      id: j['id'] as String,
      level: (j['level'] as num?)?.toInt() ?? 0,
      world: (j['world'] as num?)?.toInt() ?? 0,
      seed: (j['seed'] as num?)?.toInt() ?? 0,
      rows: (j['rows'] as num).toInt(),
      cols: (j['cols'] as num).toInt(),
      nodes: (j['nodes'] as List).map((n) => GridPoint((n[0] as num).toInt(), (n[1] as num).toInt())).toList(),
      edges: (j['edges'] as List).map((e) => ints(e)).toList(),
      start: ints(j['start']),
      end: ints(j['end']),
      solution: ints(j['sol']),
      difficulty: (j['difficulty'] as String?) ?? '',
    );
  }

  int get nodeCount => nodes.length;

  bool isEdge(int a, int b) => adj[a].contains(b);

  bool canStartAt(int node) => start.isEmpty || start.contains(node);

  /// Returns null if [route] solves the puzzle, otherwise a reason.
  String? validate(List<int> route) {
    if (route.length != nodeCount) return 'Visit every dot';
    if (route.toSet().length != nodeCount) return 'Each dot only once';
    if (route.any((v) => v < 0 || v >= nodeCount)) return 'Unknown dot';
    if (!canStartAt(route.first)) return 'Start at the marked dot';
    if (end.isNotEmpty && !end.contains(route.last)) return 'Finish at the marked dot';
    for (var i = 0; i + 1 < route.length; i++) {
      if (!isEdge(route[i], route[i + 1])) return 'Follow the lines';
    }
    return null;
  }

  /// Completes [prefix] into a full solution with bounded DFS, or null.
  List<int>? solveFrom(List<int> prefix, {int budget = 30000}) {
    final n = nodeCount;
    final visited = List<bool>.filled(n, false);
    final path = <int>[];
    var steps = 0;

    bool dfs() {
      if (++steps > budget) return false;
      if (path.length == n) return end.isEmpty || end.contains(path.last);
      final cur = path.last;
      // Try low-degree neighbours first (Warnsdorff heuristic).
      final opts = adj[cur].where((w) => !visited[w]).toList()
        ..sort((a, b) => adj[a].where((x) => !visited[x]).length.compareTo(adj[b].where((x) => !visited[x]).length));
      for (final w in opts) {
        visited[w] = true;
        path.add(w);
        if (dfs()) return true;
        path.removeLast();
        visited[w] = false;
      }
      return false;
    }

    if (prefix.isNotEmpty) {
      for (var i = 0; i < prefix.length; i++) {
        if (visited[prefix[i]] || (i > 0 && !isEdge(prefix[i - 1], prefix[i]))) return null;
        visited[prefix[i]] = true;
        path.add(prefix[i]);
      }
      return dfs() ? List.of(path) : null;
    }
    final starts = start.isNotEmpty ? start : List.generate(n, (i) => i);
    for (final s in starts) {
      visited[s] = true;
      path.add(s);
      if (dfs()) return List.of(path);
      path.clear();
      visited[s] = false;
    }
    return null;
  }

  /// Next node to draw from [prefix]. Returns -1 if the current route is a dead
  /// end (player must undo), or null if no hint could be computed.
  int? hintNext(List<int> prefix) {
    bool isPrefix(List<int> sol) {
      if (sol.length < prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (sol[i] != prefix[i]) return false;
      }
      return true;
    }

    if (solution.isNotEmpty) {
      if (isPrefix(solution)) return solution[prefix.length];
      final rev = solution.reversed.toList();
      if (validate(rev) == null && isPrefix(rev)) return rev[prefix.length];
    }
    final s = solveFrom(prefix);
    if (s != null) return s[prefix.length];
    return prefix.isEmpty ? null : -1;
  }
}

/// Seeded generator used for Endless, Time Attack and offline Daily practice.
/// `difficulty` is roughly equivalent to a Classic level number (1..5000).
class PuzzleGenerator {
  static Puzzle generate({required int seed, required int difficulty, String id = 'gen'}) {
    final rng = Random(seed);
    final level = difficulty.clamp(4, 5000);
    final n = min(35, 5 + (sqrt(level) * 0.43).floor());
    final cols = min(6, max(3, sqrt(n * 1.3).ceil()));
    var rows = min(8, max(3, (n * 1.3 / cols).ceil()));
    while (rows * cols < n + 2) {
      rows++;
    }
    final diagonals = level > 12;
    final extra = 0.2 + 0.5 * (level - 1) / 4999;

    final dirs = <List<int>>[
      [1, 0], [-1, 0], [0, 1], [0, -1],
      if (diagonals) ...[[1, 1], [1, -1], [-1, 1], [-1, -1]],
    ];
    String diagKey(GridPoint a, GridPoint b) => '${min(a.x, b.x)},${min(a.y, b.y)}';
    bool isDiag(GridPoint a, GridPoint b) => a.x != b.x && a.y != b.y;

    for (var attempt = 0; attempt < 100; attempt++) {
      final path = <GridPoint>[GridPoint(rng.nextInt(cols), rng.nextInt(rows))];
      final used = <GridPoint>{path.first};
      final diagUsed = <String>{};
      var steps = 0;

      bool extend() {
        if (path.length == n) return true;
        if (++steps > 4000) return false;
        final cur = path.last;
        final opts = <GridPoint>[];
        for (final d in dirs) {
          final c = GridPoint(cur.x + d[0], cur.y + d[1]);
          if (c.x < 0 || c.y < 0 || c.x >= cols || c.y >= rows || used.contains(c)) continue;
          if (isDiag(cur, c) && diagUsed.contains(diagKey(cur, c))) continue;
          opts.add(c);
        }
        opts.shuffle(rng);
        for (final c in opts) {
          final diag = isDiag(cur, c);
          if (diag) diagUsed.add(diagKey(cur, c));
          path.add(c);
          used.add(c);
          if (extend()) return true;
          path.removeLast();
          used.remove(c);
          if (diag) diagUsed.remove(diagKey(cur, c));
        }
        return false;
      }

      if (!extend()) continue;
      final cells = List<GridPoint>.of(path)..sort((a, b) => a.y != b.y ? a.y - b.y : a.x - b.x);
      final idx = {for (var i = 0; i < cells.length; i++) cells[i]: i};
      final edgeSet = <String>{};
      final edges = <List<int>>[];
      void addEdge(int a, int b) {
        final k = a < b ? '$a-$b' : '$b-$a';
        if (edgeSet.add(k)) edges.add([min(a, b), max(a, b)]);
      }

      for (var i = 0; i + 1 < path.length; i++) {
        addEdge(idx[path[i]]!, idx[path[i + 1]]!);
      }
      final cand = <List<GridPoint>>[];
      for (final a in cells) {
        for (final b in cells) {
          if (idx[a]! < idx[b]! && max((a.x - b.x).abs(), (a.y - b.y).abs()) == 1) {
            if (isDiag(a, b) && !diagonals) continue;
            cand.add([a, b]);
          }
        }
      }
      cand.shuffle(rng);
      for (final c in cand) {
        final a = c[0], b = c[1];
        final k = idx[a]! < idx[b]! ? '${idx[a]}-${idx[b]}' : '${idx[b]}-${idx[a]}';
        if (edgeSet.contains(k) || rng.nextDouble() >= extra) continue;
        if (isDiag(a, b)) {
          if (diagUsed.contains(diagKey(a, b))) continue;
          diagUsed.add(diagKey(a, b));
        }
        addEdge(idx[a]!, idx[b]!);
      }
      final sol = path.map((c) => idx[c]!).toList();
      return Puzzle(
        id: id,
        level: 0,
        world: 0,
        seed: seed,
        rows: rows,
        cols: cols,
        nodes: cells,
        edges: edges,
        start: level > 30 && seed % 4 == 0 ? [sol.first] : const [],
        solution: sol,
        difficulty: 'generated',
      );
    }
    throw StateError('generator failed for seed $seed');
  }
}
