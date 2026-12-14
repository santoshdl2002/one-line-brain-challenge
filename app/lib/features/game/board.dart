import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/engine/puzzle.dart';
import '../../core/theme.dart';

/// Holds the player's route for one puzzle and applies the rules on input.
class BoardController extends ChangeNotifier {
  final Puzzle puzzle;
  final bool strictLift;
  final bool haptics;
  final void Function(List<int> route, int ms) onSolved;

  final List<int> path = [];
  int? invalidNode;
  int? hintNode;
  Offset? drag;
  bool solved = false;
  final Stopwatch watch = Stopwatch();

  BoardController({
    required this.puzzle,
    required this.onSolved,
    this.strictLift = false,
    this.haptics = true,
    List<int>? resume,
  }) {
    if (_validPrefix(resume)) path.addAll(resume!);
  }

  bool _validPrefix(List<int>? r) {
    if (r == null || r.isEmpty || !puzzle.canStartAt(r.first)) return false;
    if (r.toSet().length != r.length || r.any((v) => v < 0 || v >= puzzle.nodeCount)) return false;
    for (var i = 0; i + 1 < r.length; i++) {
      if (!puzzle.isEdge(r[i], r[i + 1])) return false;
    }
    return true;
  }

  double get progress => path.length / puzzle.nodeCount;

  void _buzz({bool error = false}) {
    if (!haptics) return;
    error ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
  }

  void _flash(int node) {
    invalidNode = node;
    _buzz(error: true);
    Future.delayed(const Duration(milliseconds: 350), () {
      if (invalidNode == node) {
        invalidNode = null;
        notifyListeners();
      }
    });
  }

  void touchStart(int? node) {
    if (solved || node == null) return;
    if (path.isNotEmpty && node == path.last) return; // continue from the end
    if (path.length > 1 && path.contains(node)) {
      // Touching an earlier dot rewinds the route to that dot.
      path.removeRange(path.indexOf(node) + 1, path.length);
    } else if (!puzzle.canStartAt(node)) {
      _flash(node);
      notifyListeners();
      return;
    } else {
      path
        ..clear()
        ..add(node);
    }
    watch.start();
    hintNode = null;
    _buzz();
    notifyListeners();
  }

  void touchMove(Offset pos, int? node) {
    if (solved || path.isEmpty) return;
    drag = pos;
    if (node != null && node != path.last) {
      if (path.length >= 2 && node == path[path.length - 2]) {
        path.removeLast(); // drag back = undo
        _buzz();
      } else if (!path.contains(node) && puzzle.isEdge(path.last, node)) {
        path.add(node);
        if (hintNode == node) hintNode = null;
        _buzz();
        _checkSolved();
      } else if (invalidNode != node) {
        _flash(node);
      }
    }
    notifyListeners();
  }

  void touchEnd() {
    drag = null;
    if (!solved && strictLift && path.isNotEmpty) {
      _flash(path.last);
      path.clear();
    }
    notifyListeners();
  }

  void _checkSolved() {
    if (path.length != puzzle.nodeCount) return;
    if (puzzle.validate(path) == null) {
      solved = true;
      watch.stop();
      drag = null;
      if (haptics) HapticFeedback.mediumImpact();
      onSolved(List.of(path), max(watch.elapsedMilliseconds, 1));
    } else {
      _flash(path.last);
    }
  }

  void undo() {
    if (solved || path.isEmpty) return;
    path.removeLast();
    notifyListeners();
  }

  void restart() {
    if (solved) return;
    path.clear();
    hintNode = null;
    notifyListeners();
  }

  /// Returns false when the current route is a dead end and must be undone.
  bool showHint() {
    final next = puzzle.hintNext(path);
    if (next == null) return false;
    if (next == -1) {
      // Rewind to the longest prefix that can still be completed.
      while (path.isNotEmpty && puzzle.solveFrom(path, budget: 20000) == null) {
        path.removeLast();
      }
      final again = puzzle.hintNext(path);
      hintNode = (again == null || again < 0) ? null : again;
    } else {
      hintNode = next;
    }
    notifyListeners();
    return hintNode != null;
  }
}

class BoardView extends StatefulWidget {
  final BoardController controller;
  final bool reducedMotion;
  const BoardView({super.key, required this.controller, this.reducedMotion = false});
  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void initState() {
    super.initState();
    if (!widget.reducedMotion) _pulse.repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return LayoutBuilder(builder: (context, box) {
      final geo = BoardGeometry(c.puzzle, box.biggest);
      return Semantics(
        label: 'Puzzle board with ${c.puzzle.nodeCount} dots. ${c.path.length} connected.',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => c.touchStart(geo.hit(d.localPosition, generous: true)),
          onPanUpdate: (d) => c.touchMove(d.localPosition, geo.hit(d.localPosition)),
          onPanEnd: (_) => c.touchEnd(),
          onPanCancel: c.touchEnd,
          onTapDown: (d) => c.touchStart(geo.hit(d.localPosition, generous: true)),
          child: AnimatedBuilder(
            animation: Listenable.merge([c, _pulse]),
            builder: (context, _) => CustomPaint(
              size: box.biggest,
              painter: BoardPainter(c, geo, widget.reducedMotion ? 0.5 : _pulse.value),
            ),
          ),
        ),
      );
    });
  }
}

class BoardGeometry {
  final Puzzle puzzle;
  late final double cell;
  late final Offset origin;
  BoardGeometry(this.puzzle, Size size) {
    cell = min(size.width / puzzle.cols, size.height / puzzle.rows);
    origin = Offset((size.width - cell * puzzle.cols) / 2, (size.height - cell * puzzle.rows) / 2);
  }

  Offset pos(int i) => origin + Offset((puzzle.nodes[i].x + 0.5) * cell, (puzzle.nodes[i].y + 0.5) * cell);
  double get dotRadius => min(cell * 0.17, 26);

  int? hit(Offset p, {bool generous = false}) {
    final radius = cell * (generous ? 0.5 : 0.36);
    int? best;
    var bestD = double.infinity;
    for (var i = 0; i < puzzle.nodeCount; i++) {
      final d = (pos(i) - p).distance;
      if (d < radius && d < bestD) {
        best = i;
        bestD = d;
      }
    }
    return best;
  }
}

class BoardPainter extends CustomPainter {
  final BoardController c;
  final BoardGeometry g;
  final double pulse;
  BoardPainter(this.c, this.g, this.pulse);

  @override
  void paint(Canvas canvas, Size size) {
    final p = c.puzzle;
    final n = p.nodeCount;
    final stroke = max(4.0, g.cell * 0.075);
    Color colorAt(int i) => AppColors.pathColor(n <= 1 ? 0 : i / (n - 1));

    // Permitted lines.
    final base = Paint()
      ..color = const Color(0xFF3A3F6B)
      ..strokeWidth = stroke * 0.7
      ..strokeCap = StrokeCap.round;
    for (final e in p.edges) {
      canvas.drawLine(g.pos(e[0]), g.pos(e[1]), base);
    }

    // Drawn route with soft glow.
    for (var i = 0; i + 1 < c.path.length; i++) {
      final a = g.pos(c.path[i]), b = g.pos(c.path[i + 1]);
      final shader = LinearGradient(colors: [colorAt(i), colorAt(i + 1)]).createShader(Rect.fromPoints(a, b));
      canvas.drawLine(a, b, Paint()
        ..shader = shader
        ..strokeWidth = stroke * 2.2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawLine(a, b, Paint()
        ..shader = shader
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round);
    }

    // Live segment to the finger.
    if (c.drag != null && c.path.isNotEmpty && !c.solved) {
      canvas.drawLine(g.pos(c.path.last), c.drag!, Paint()
        ..color = colorAt(c.path.length - 1).withValues(alpha: 0.55)
        ..strokeWidth = stroke * 0.8
        ..strokeCap = StrokeCap.round);
    }

    // Dots.
    final r = g.dotRadius;
    final order = {for (var i = 0; i < c.path.length; i++) c.path[i]: i};
    for (var i = 0; i < n; i++) {
      final o = g.pos(i);
      final idx = order[i];
      if (i == c.invalidNode) {
        canvas.drawCircle(o, r * 1.5, Paint()..color = AppColors.error.withValues(alpha: 0.45));
      }
      if (i == c.hintNode) {
        canvas.drawCircle(o, r * (1.5 + 0.4 * pulse), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = AppColors.gold);
      }
      if (idx != null) {
        final col = colorAt(idx);
        if (idx == c.path.length - 1 && !c.solved) {
          canvas.drawCircle(o, r * (1.5 + 0.25 * pulse), Paint()
            ..color = col.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
        }
        canvas.drawCircle(o, r * 1.15, Paint()..color = col);
        canvas.drawCircle(o, r * 0.7, Paint()..color = Colors.white);
      } else {
        canvas.drawCircle(o, r, Paint()..color = const Color(0xFF2B3160));
        canvas.drawCircle(o, r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.neon.withValues(alpha: 0.35));
      }
      // Start / end markers (shape, not just colour).
      if (p.start.contains(i)) _marker(canvas, o, r, AppColors.success, 'S');
      if (p.end.contains(i)) _marker(canvas, o, r, AppColors.gold, 'E');
    }
  }

  void _marker(Canvas canvas, Offset o, double r, Color color, String label) {
    canvas.drawCircle(o, r * 1.45, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = color);
    final tp = TextPainter(
      text: TextSpan(text: label, style: TextStyle(color: color, fontSize: r * 0.8, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, o + Offset(r * 1.2, -r * 2.1));
  }

  @override
  bool shouldRepaint(covariant BoardPainter old) => true;
}
