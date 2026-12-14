import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../core/theme.dart';
import '../../services/api.dart';
import '../../services/store.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _editName(BuildContext context) async {
    final c = TextEditingController(text: store.nickname);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nickname'),
        content: TextField(controller: c, maxLength: 24, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.length < 2) return;
    await store.setNickname(name);
    try {
      await api.patch('/profile/', {'nickname': name});
    } on ApiException catch (_) {
      // Saved locally; the server copy updates on the next successful edit.
    }
  }

  Future<void> _server(BuildContext context) async {
    final c = TextEditingController(text: store.apiUrl);
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Server URL'),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'https://api.example.com/api/v1')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (url != null && url.startsWith('http')) await store.setApiUrl(url);
  }

  Future<void> _sync(BuildContext context) async {
    final m = ScaffoldMessenger.of(context);
    try {
      final n = await api.syncPending();
      m.showSnackBar(SnackBar(content: Text(n == 0 ? 'Everything is synced.' : 'Synced $n result(s).')));
    } on ApiException catch (e) {
      m.showSnackBar(SnackBar(content: Text('Sync failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Background(
      child: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: AppColors.purple,
                child: Text(store.nickname.characters.first.toUpperCase(), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(store.nickname, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text('Level ${store.playerLevel} • ${store.xp} XP', style: const TextStyle(color: AppColors.text2)),
                ]),
              ),
              IconButton(tooltip: 'Edit nickname', onPressed: () => _editName(context), icon: const Icon(Icons.edit_rounded)),
            ]),
            const SizedBox(height: 20),
            const Text('Achievements', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (final a in achievements)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(store.unlocked.containsKey(a.code) ? Icons.emoji_events_rounded : Icons.lock_outline_rounded,
                      color: store.unlocked.containsKey(a.code) ? AppColors.gold : AppColors.text2),
                  title: Text(a.title),
                  subtitle: Text(a.description, style: const TextStyle(color: AppColors.text2)),
                ),
              ),
            const SizedBox(height: 12),
            const Text('Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SwitchListTile(
              title: const Text('Haptics'),
              value: store.haptics,
              onChanged: (v) => store.setSetting('haptics', v),
            ),
            SwitchListTile(
              title: const Text('Strict mode'),
              subtitle: const Text('Lifting your finger resets the line', style: TextStyle(color: AppColors.text2)),
              value: store.strictLift,
              onChanged: (v) => store.setSetting('strictLift', v),
            ),
            SwitchListTile(
              title: const Text('Reduce motion'),
              value: store.reducedMotion,
              onChanged: (v) => store.setSetting('reducedMotion', v),
            ),
            ListTile(
              title: const Text('Cloud sync'),
              subtitle: Text(
                  store.pending.isEmpty ? 'All results synced' : '${store.pending.length} result(s) waiting to sync',
                  style: const TextStyle(color: AppColors.text2)),
              trailing: const Icon(Icons.sync_rounded),
              onTap: () => _sync(context),
            ),
            ListTile(
              title: const Text('Server'),
              subtitle: Text(store.apiUrl, style: const TextStyle(color: AppColors.text2)),
              trailing: const Icon(Icons.dns_rounded),
              onTap: () => _server(context),
            ),
            ListTile(
              title: const Text('How to play'),
              trailing: const Icon(Icons.help_outline_rounded),
              onTap: () => showHowToPlay(context),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text('One Line – Brain Challenge • v1.0.0\nRUDVEX TECHNOLOGIES',
                  textAlign: TextAlign.center, style: TextStyle(color: AppColors.text2, fontSize: 12)),
            ),
          ]),
        ),
      ),
    );
  }
}

Future<void> showHowToPlay(BuildContext context) => showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('How to play'),
        content: const Text(
          'Connect every dot using one continuous line.\n\n'
          '1. Touch a dot to start.\n'
          '2. Drag along the lines to the next dot.\n'
          '3. Visit every dot exactly once.\n\n'
          'Drag back to undo. Use hints if you get stuck. Hint-free solves earn 3 stars.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          FilledButton(
              onPressed: () {
                store.setSetting('onboarded', true);
                Navigator.pop(ctx);
              },
              child: const Text("Let's go")),
        ],
      ),
    );
