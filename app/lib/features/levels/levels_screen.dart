import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/theme.dart';
import '../../services/level_repository.dart';
import '../game/game_screen.dart';

class LevelsScreen extends StatelessWidget {
  const LevelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Background(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(padding: const EdgeInsets.all(20), children: [
            const Text('Worlds', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('${store.levelsCompleted} of ${levels.count} levels complete', style: const TextStyle(color: AppColors.text2)),
            const SizedBox(height: 16),
            for (final w in levels.worlds) ...[
              _WorldCard(w),
              const SizedBox(height: 12),
            ],
          ]),
        ),
      ),
    );
  }
}

class _WorldCard extends StatelessWidget {
  final WorldInfo w;
  const _WorldCard(this.w);
  @override
  Widget build(BuildContext context) {
    final done = store.completedIn(w);
    final unlocked = store.isUnlocked(w.first);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: unlocked ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => WorldLevelsScreen(w))) : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: unlocked ? const LinearGradient(colors: [AppColors.purple, AppColors.pink]) : null,
                color: unlocked ? null : AppColors.bg2,
              ),
              child: unlocked
                  ? Text('${w.number}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))
                  : const Icon(Icons.lock_rounded, color: AppColors.text2),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(w.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                Text('Levels ${w.first}–${w.last} • ${w.difficulty}', style: const TextStyle(color: AppColors.text2, fontSize: 13)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                      value: done / w.count, minHeight: 6, backgroundColor: AppColors.bg2, color: AppColors.neon),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Text('$done/${w.count}', style: const TextStyle(color: AppColors.text2)),
          ]),
        ),
      ),
    );
  }
}

class WorldLevelsScreen extends StatelessWidget {
  final WorldInfo w;
  const WorldLevelsScreen(this.w, {super.key});

  @override
  Widget build(BuildContext context) {
    final current = store.highestUnlocked;
    final initial = ((current.clamp(w.first, w.last) - w.first) ~/ 5) * 76.0;
    return Scaffold(
      appBar: AppBar(title: Text('World ${w.number}: ${w.name}')),
      body: Background(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => GridView.builder(
            controller: ScrollController(initialScrollOffset: initial > 300 ? initial - 200 : 0),
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 76, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.9),
            itemCount: w.count,
            itemBuilder: (context, i) {
              final n = w.first + i;
              final res = store.progress[n];
              final open = store.isUnlocked(n);
              final isCurrent = n == current;
              return Semantics(
                button: open,
                label: 'Level $n${res != null ? ', ${res.stars} stars' : open ? '' : ', locked'}',
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: open
                      ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => GameScreen(mode: GameMode.classic, level: n)))
                      : null,
                  child: Container(
                    decoration: BoxDecoration(
                      color: res != null ? AppColors.purple.withValues(alpha: 0.35) : AppColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: isCurrent ? AppColors.neon : Colors.transparent, width: 2),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      open
                          ? Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))
                          : const Icon(Icons.lock_rounded, size: 18, color: AppColors.text2),
                      const SizedBox(height: 4),
                      if (res != null) StarRow(res.stars, size: 12),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
