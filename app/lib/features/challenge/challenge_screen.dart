import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/engine/puzzle.dart';
import '../../core/theme.dart';
import '../../services/api.dart';
import '../../services/store.dart';
import '../game/game_screen.dart';

class ChallengeScreen extends StatefulWidget {
  const ChallengeScreen({super.key});
  @override
  State<ChallengeScreen> createState() => _ChallengeScreenState();
}

class _ChallengeScreenState extends State<ChallengeScreen> {
  bool loading = false;

  Future<void> _playDaily() async {
    setState(() => loading = true);
    var date = AppStore.today();
    Puzzle puzzle;
    var online = false;
    try {
      final r = await api.get('/daily/today/');
      date = r['date'] as String;
      puzzle = Puzzle.fromJson((r['puzzle'] as Map).cast<String, dynamic>());
      online = true;
    } on ApiException catch (e) {
      // Offline: a deterministic local practice puzzle for today (not ranked).
      final seed = int.parse(date.replaceAll('-', ''));
      puzzle = PuzzleGenerator.generate(seed: seed, difficulty: 1200 + seed % 1500, id: 'daily_local_$seed');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e. Playing offline practice puzzle.')));
      }
    }
    if (!mounted) return;
    setState(() => loading = false);
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => GameScreen(mode: GameMode.daily, puzzle: puzzle, date: date, online: online)));
  }

  void _open(GameMode mode) => Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(mode: mode)));

  @override
  Widget build(BuildContext context) {
    return Background(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final todayMs = store.dailyBest[AppStore.today()];
            return ListView(padding: const EdgeInsets.all(20), children: [
              const Text('Challenges', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              _ModeCard(
                icon: Icons.today_rounded,
                title: 'Daily Challenge',
                subtitle: todayMs == null
                    ? "One shared puzzle for everyone today. Fastest valid time wins. +25 coins."
                    : "Solved today in ${formatMs(todayMs)}. Play again to beat your time.",
                trailing: 'Streak ${store.streak}🔥',
                busy: loading,
                onTap: loading ? null : _playDaily,
              ),
              _ModeCard(
                icon: Icons.timer_rounded,
                title: 'Time Attack',
                subtitle: 'Solve as many puzzles as you can in 2 minutes. +5s per solve.',
                trailing: 'Best ${store.bestTimeAttack}',
                onTap: () => _open(GameMode.timeAttack),
              ),
              _ModeCard(
                icon: Icons.all_inclusive_rounded,
                title: 'Endless',
                subtitle: 'Procedurally generated puzzles that keep getting harder. Fully offline.',
                trailing: 'Best ${store.bestEndless}',
                onTap: () => _open(GameMode.endless),
              ),
              const SizedBox(height: 8),
              const Text('Rules', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                '• Connect every dot with one continuous line.\n'
                '• Move only along the drawn lines, and visit each dot once.\n'
                '• Dots marked S / E are required start / end points.\n'
                '• Drag back over the last dot to undo a step.',
                style: TextStyle(color: AppColors.text2, height: 1.5),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;
  final bool busy;
  const _ModeCard(
      {required this.icon, required this.title, required this.subtitle, required this.trailing, this.onTap, this.busy = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(colors: [AppColors.cyan, AppColors.purple])),
                  child: busy
                      ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Icon(icon, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: AppColors.text2, fontSize: 13)),
                  ]),
                ),
                const SizedBox(width: 8),
                Text(trailing, style: const TextStyle(color: AppColors.neon, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );
}
