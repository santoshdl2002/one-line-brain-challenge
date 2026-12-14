import 'services/api.dart';
import 'services/level_repository.dart';
import 'services/store.dart';

/// App-wide singletons, initialised once in main().
late final LevelRepository levels;
late final AppStore store;
late final Api api;

/// Best-effort background sync of queued completions (silently waits when offline).
Future<void> syncQuietly() async {
  try {
    await api.syncPending();
  } catch (_) {}
}
