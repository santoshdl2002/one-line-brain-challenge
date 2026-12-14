import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/engine/puzzle.dart';
import '../../core/theme.dart';
import '../../services/api.dart';
import '../../services/store.dart';
import 'board.dart';

enum GameMode { classic, daily, endless, timeAttack }

class GameScreen extends StatefulWidget {
  final GameMode mode;
  final int level;
  final Puzzle? puzzle; // daily puzzle
  final String? date; // daily date
  final bool online; // daily fetched from server (rankable)
  const GameScreen({super.key, required this.mode, this.level = 1, this.puzzle, this.date, this.online = false});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late Puzzle puzzle;
  late BoardController ctrl;
  int hintsUsed = 0;
  int solvedRun = 0;
  int secondsLeft = 120;
  Timer? timer;
  final _rng = Random();

  bool get classic => widget.mode == GameMode.classic;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    if (widget.mode == GameMode.timeAttack) {
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => secondsLeft--);
        if (secondsLeft <= 0) _timeUp();
      });
    }
  }

  Puzzle _generated() {
    final diff = widget.mode == GameMode.timeAttack ? 8 + solvedRun * 70 : 20 + solvedRun * 60;
    return PuzzleGenerator.generate(seed: _rng.nextInt(1 << 31), difficulty: diff, id: 'gen_$solvedRun');
  }

  void _load() {
    puzzle = switch (widget.mode) {
      GameMode.classic => levels.level(widget.level),
      GameMode.daily => widget.puzzle!,
      _ => _generated(),
    };
    hintsUsed = 0;
    ctrl = BoardController(
      puzzle: puzzle,
      onSolved: _onSolved,
      strictLift: store.strictLift,
      haptics: store.haptics,
      resume: classic ? store.inProgress[puzzle.id] : null,
    );
  }

  void _saveProgress() {
    if (classic && !ctrl.solved) store.saveInProgress(puzzle.id, ctrl.path);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _saveProgress();
  }

  @override
  void dispose() {
    _saveProgress();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    ctrl.dispose();
    super.dispose();
  }

  Future<void> _onSolved(List<int> route, int ms) async {
    switch (widget.mode) {
      case GameMode.classic:
        final out = await store.completeLevel(
            level: widget.level, puzzleId: puzzle.id, seed: puzzle.seed, route: route, ms: ms, hintsUsed: hintsUsed);
        syncQuietly();
        if (!mounted) return;
        await Future.delayed(const Duration(milliseconds: 350));
        if (mounted) _showCompletion(out.stars, ms, out.coins, out.unlocked);
      case GameMode.daily:
        final unlocked = await store.recordDaily(widget.date!, ms);
        String? rankText;
        if (widget.online) {
          try {
            final r = await api.post('/daily/submit/', {'date': widget.date, 'route': route, 'completion_time_ms': ms});
            rankText = r['status'] == 'accepted' ? 'Global rank #${r['rank']}' : 'Not ranked: ${r['reason']}';
          } on ApiException catch (e) {
            rankText = 'Saved offline. Ranking unavailable: $e';
          }
        }
        if (mounted) _showCompletion(AppStore.starsFor(hintsUsed), ms, 25, unlocked, note: rankText);
      case GameMode.endless:
        solvedRun++;
        await store.recordEndless(solvedRun);
        _next();
      case GameMode.timeAttack:
        solvedRun++;
        secondsLeft += 5;
        _next();
    }
  }

  void _next() {
    Future.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        ctrl.dispose();
        _load();
      });
    });
  }

  Future<void> _timeUp() async {
    timer?.cancel();
    final unlocked = await store.recordTimeAttack(solvedRun);
    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text("Time's up!"),
        content: Text('You solved $solvedRun puzzle${solvedRun == 1 ? '' : 's'}.\n'
            'Best: ${store.bestTimeAttack}  •  +${solvedRun * 2} coins'
            '${unlocked.isEmpty ? '' : '\n\n🏆 ${unlocked.map((a) => a.title).join(', ')}'}'),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context)..pop()..pop(), child: const Text('Done')),
        ],
      ),
    );
  }

  Future<void> _hint() async {
    if (ctrl.solved) return;
    if (store.hints <= 0 && store.coins < AppStore.hintCost) {
      _toast('No hints left. Solve new levels to earn coins (a hint costs ${AppStore.hintCost}).');
      return;
    }
    if (!ctrl.showHint()) {
      _toast('No hint available right now. Try restarting.');
      return;
    }
    await store.spendHint();
    setState(() => hintsUsed++);
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(msg)));

  void _showCompletion(int stars, int ms, int coins, List<Achievement> unlocked, {String? note}) {
    final hasNext = classic && widget.level < levels.count;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        title: Column(children: [
          const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 48),
          const SizedBox(height: 8),
          Text(classic ? 'Level ${widget.level} complete!' : 'Daily challenge solved!', textAlign: TextAlign.center),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          StarRow(stars, size: 36),
          const SizedBox(height: 12),
          Text('Time ${formatMs(ms)}', style: const TextStyle(color: AppColors.text2)),
          if (coins > 0) Text('+$coins coins', style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700)),
          if (note != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(note, textAlign: TextAlign.center)),
          for (final a in unlocked)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('🏆 Achievement: ${a.title}', style: const TextStyle(color: AppColors.neon)),
            ),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          if (classic)
            OutlinedButton(
              onPressed: () {
                Navigator.pop(dctx);
                setState(() {
                  ctrl.dispose();
                  _load();
                });
              },
              child: const Text('Replay'),
            ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dctx);
              if (hasNext) {
                Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => GameScreen(mode: GameMode.classic, level: widget.level + 1)));
              } else {
                Navigator.pop(context);
              }
            },
            child: Text(hasNext ? 'Next level' : 'Done'),
          ),
        ],
      ),
    );
  }

  String get _title => switch (widget.mode) {
        GameMode.classic => 'Level ${widget.level}',
        GameMode.daily => 'Daily ${widget.date}',
        GameMode.endless => 'Endless • $solvedRun',
        GameMode.timeAttack => 'Time Attack • $solvedRun',
      };

  @override
  Widget build(BuildContext context) {
    final worldName = classic ? levels.worldOf(widget.level).name : null;
    return Scaffold(
      body: Background(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
              child: Row(children: [
                IconButton(
                    tooltip: 'Back', icon: const Icon(Icons.arrow_back_ios_new_rounded), onPressed: () => Navigator.maybePop(context)),
                Expanded(
                  child: Column(children: [
                    Text(_title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    if (worldName != null) Text(worldName, style: const TextStyle(color: AppColors.text2, fontSize: 12)),
                  ]),
                ),
                if (widget.mode == GameMode.timeAttack)
                  _Pill(icon: Icons.timer_outlined, text: '${secondsLeft}s', color: secondsLeft <= 10 ? AppColors.error : AppColors.neon)
                else
                  ListenableBuilder(
                    listenable: store,
                    builder: (_, __) => _Pill(icon: Icons.monetization_on_rounded, text: '${store.coins}', color: AppColors.gold),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: ListenableBuilder(
                listenable: ctrl,
                builder: (_, __) => Column(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: ctrl.progress,
                      minHeight: 6,
                      backgroundColor: AppColors.card,
                      color: ctrl.solved ? AppColors.success : AppColors.purple,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ctrl.path.isEmpty
                        ? (puzzle.start.isNotEmpty ? 'Start on the dot marked S' : 'Touch any dot and trace through all of them')
                        : '${ctrl.path.length} / ${puzzle.nodeCount} dots',
                    style: const TextStyle(color: AppColors.text2, fontSize: 13),
                  ),
                ]),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: BoardView(key: ValueKey(puzzle.id + puzzle.seed.toString()), controller: ctrl, reducedMotion: store.reducedMotion),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _Action(icon: Icons.refresh_rounded, label: 'Restart', onTap: ctrl.restart),
                _Action(icon: Icons.undo_rounded, label: 'Undo', onTap: ctrl.undo),
                ListenableBuilder(
                  listenable: store,
                  builder: (_, __) => _Action(
                    icon: Icons.lightbulb_outline_rounded,
                    label: store.hints > 0 ? 'Hint (${store.hints})' : 'Hint (${AppStore.hintCost}c)',
                    onTap: _hint,
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

String formatMs(int ms) {
  final s = ms / 1000;
  if (s < 60) return '${s.toStringAsFixed(1)}s';
  return '${s ~/ 60}m ${(s % 60).floor().toString().padLeft(2, '0')}s';
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Pill({required this.icon, required this.text, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Action({required this.icon, required this.label, required this.onTap});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.purple.withValues(alpha: 0.4)),
                ),
                child: Icon(icon, color: AppColors.neon),
              ),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.text2)),
            ]),
          ),
        ),
      );
}
