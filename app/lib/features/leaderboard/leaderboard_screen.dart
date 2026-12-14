import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/theme.dart';
import '../../services/api.dart';
import '../game/game_screen.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  static const tabs = {'Global': '/leaderboards/global/', 'Weekly': '/leaderboards/weekly/', 'Daily': '/daily/leaderboard/', 'Friends': '/leaderboards/friends/'};
  String tab = 'Global';
  Future<Map<String, dynamic>>? future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      future = () async {
        await syncQuietly();
        return (await api.get(tabs[tab]!) as Map).cast<String, dynamic>();
      }();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Background(
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 8, 8),
            child: Row(children: [
              const Expanded(child: Text('Rankings', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800))),
              IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
            ]),
          ),
          SegmentedButton<String>(
            segments: [for (final t in tabs.keys) ButtonSegment(value: t, label: Text(t))],
            selected: {tab},
            showSelectedIcon: false,
            onSelectionChanged: (s) {
              tab = s.first;
              _load();
            },
          ),
          const SizedBox(height: 8),
          Expanded(
            child: FutureBuilder<Map<String, dynamic>>(
              future: future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  final msg = snap.error is ApiException ? '${snap.error}' : 'Could not load rankings';
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.text2),
                        const SizedBox(height: 12),
                        Text(msg, textAlign: TextAlign.center),
                        const SizedBox(height: 4),
                        const Text('Classic mode works fully offline.', style: TextStyle(color: AppColors.text2)),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: _load, child: const Text('Retry')),
                      ]),
                    ),
                  );
                }
                final data = snap.data!;
                final rows = (data['results'] as List).cast<Map>();
                if (rows.isEmpty) {
                  return Center(
                      child: Text(data['note'] as String? ?? 'No entries yet. Be the first!',
                          style: const TextStyle(color: AppColors.text2)));
                }
                return ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                  for (final r in rows) _row(r),
                  if (data['tie_break'] != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('Tie-break: ${data['tie_break']}',
                          textAlign: TextAlign.center, style: const TextStyle(color: AppColors.text2, fontSize: 12)),
                    ),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map r) {
    final rank = r['rank'] as int;
    final daily = r.containsKey('time_ms');
    final medal = [AppColors.gold, const Color(0xFFC0C8D8), const Color(0xFFCD8A5B)];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: rank <= 3 ? medal[rank - 1] : AppColors.bg2,
          foregroundColor: rank <= 3 ? Colors.black : Colors.white,
          child: Text('$rank', style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        title: Text('${r['nickname']}', style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: Text(
          daily ? formatMs(r['time_ms'] as int) : '${r['stars']}★  ${r['levels']} lv',
          style: const TextStyle(color: AppColors.neon, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
