import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/theme.dart';
import '../game/game_screen.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tab) onOpenTab;
  const HomeScreen({super.key, required this.onOpenTab});

  @override
  Widget build(BuildContext context) {
    return Background(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final next = store.highestUnlocked;
            final world = levels.worldOf(next);
            return ListView(padding: const EdgeInsets.all(20), children: [
              Row(children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.purple,
                  child: Text(store.nickname.characters.first.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(store.nickname, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    Text('Player level ${store.playerLevel}', style: const TextStyle(color: AppColors.text2)),
                  ]),
                ),
                _Stat(Icons.monetization_on_rounded, '${store.coins}', AppColors.gold),
                const SizedBox(width: 8),
                _Stat(Icons.lightbulb_rounded, '${store.hints}', AppColors.neon),
                const SizedBox(width: 8),
                _Stat(Icons.local_fire_department_rounded, '${store.streak}', AppColors.pink),
              ]),
              const SizedBox(height: 36),
              const Center(child: _Logo()),
              const SizedBox(height: 8),
              const Center(
                child: Text('ONE LINE', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 2)),
              ),
              const Center(
                child: Text('BRAIN CHALLENGE',
                    style: TextStyle(fontSize: 16, color: AppColors.neon, fontWeight: FontWeight.w700, letterSpacing: 4)),
              ),
              const SizedBox(height: 6),
              const Center(child: Text('Think • Trace • Solve', style: TextStyle(color: AppColors.text2))),
              const SizedBox(height: 32),
              FilledButton.icon(
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(store.levelsCompleted == 0 ? 'Play' : 'Continue • Level $next'),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => GameScreen(mode: GameMode.classic, level: next))),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text('World ${world.number}: ${world.name}', style: const TextStyle(color: AppColors.text2)),
              ),
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: _Tile(Icons.today_rounded, 'Daily Challenge', () => onOpenTab(2))),
                const SizedBox(width: 12),
                Expanded(child: _Tile(Icons.grid_view_rounded, 'All Levels', () => onOpenTab(1))),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _Tile(Icons.timer_rounded, 'Time Attack', () => onOpenTab(2))),
                const SizedBox(width: 12),
                Expanded(child: _Tile(Icons.leaderboard_rounded, 'Leaderboard', () => onOpenTab(3))),
              ]),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    _Big('${store.levelsCompleted}', 'Levels'),
                    _Big('${store.totalStars}', 'Stars'),
                    _Big('${store.dailyBest.length}', 'Dailies'),
                  ]),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 96,
        child: CustomPaint(painter: LogoPainter()),
      );
}

/// Brand mark: a gradient stroke through a 3x3 dot grid.
class LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    Offset p(int x, int y) => Offset(s.width * (0.18 + 0.32 * x), s.height * (0.18 + 0.32 * y));
    final route = [p(0, 0), p(1, 0), p(2, 1), p(2, 2), p(1, 2), p(0, 2)];
    final dim = [p(2, 0), p(0, 1), p(1, 1)];
    for (final d in dim) {
      canvas.drawCircle(d, s.width * 0.07, Paint()..color = const Color(0xFF3A3F55));
    }
    for (var i = 0; i + 1 < route.length; i++) {
      canvas.drawLine(route[i], route[i + 1], Paint()
        ..color = AppColors.pathColor(i / (route.length - 2))
        ..strokeWidth = s.width * 0.06
        ..strokeCap = StrokeCap.round);
    }
    for (var i = 0; i < route.length; i++) {
      canvas.drawCircle(route[i], s.width * 0.085, Paint()..color = AppColors.pathColor(i / (route.length - 1)));
      canvas.drawCircle(route[i], s.width * 0.05, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final Color color;
  const _Stat(this.icon, this.value, this.color);
  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ]);
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _Tile(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Column(children: [
              Icon(icon, color: AppColors.neon, size: 28),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class _Big extends StatelessWidget {
  final String value;
  final String label;
  const _Big(this.value, this.label);
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(color: AppColors.text2, fontSize: 12)),
      ]);
}
