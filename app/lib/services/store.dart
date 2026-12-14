import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'level_repository.dart';

class Achievement {
  final String code;
  final String title;
  final String description;
  const Achievement(this.code, this.title, this.description);
}

const achievements = [
  Achievement('first_connection', 'First Connection', 'Complete the first level'),
  Achievement('perfect_brain', 'Perfect Brain', 'Complete 50 levels'),
  Achievement('puzzle_master', 'Puzzle Master', 'Complete 500 levels'),
  Achievement('daily_champion', 'Daily Champion', 'Complete seven daily challenges'),
  Achievement('speed_genius', 'Speed Genius', 'Solve 10 puzzles in one Time Attack run'),
  Achievement('world_explorer', 'World Explorer', 'Complete one entire world'),
  Achievement('grandmaster', 'Grandmaster', 'Complete all 5,000 Classic levels'),
];

class LevelResult {
  final int stars;
  final int bestMs;
  const LevelResult(this.stars, this.bestMs);
}

class CompletionOutcome {
  final bool isNew;
  final int stars;
  final int coins;
  final List<Achievement> unlocked;
  const CompletionOutcome(this.isNew, this.stars, this.coins, this.unlocked);
}

/// Offline-first local state. Everything is saved locally first; completions
/// are also queued as idempotent sync events for the server.
class AppStore extends ChangeNotifier {
  static const coinsPerLevel = 10;
  static const hintCost = 20;
  static const defaultApi = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8000/api/v1');

  late SharedPreferences _p;
  final LevelRepository levels;
  AppStore(this.levels);

  Map<int, LevelResult> progress = {};
  int coins = 0;
  int hints = 3;
  bool haptics = true;
  bool strictLift = false;
  bool reducedMotion = false;
  bool onboarded = false;
  String apiUrl = defaultApi;
  String nickname = 'Player';
  String? token;
  late String deviceId;
  int streak = 0;
  String lastPlayDay = '';
  int bestTimeAttack = 0;
  int bestEndless = 0;
  Map<String, int> dailyBest = {};
  Map<String, String> unlocked = {};
  List<Map<String, dynamic>> pending = [];
  Map<String, List<int>> inProgress = {};

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    final prog = jsonDecode(_p.getString('progress') ?? '{}') as Map<String, dynamic>;
    progress = prog.map((k, v) => MapEntry(int.parse(k), LevelResult((v[0] as num).toInt(), (v[1] as num).toInt())));
    coins = _p.getInt('coins') ?? 0;
    hints = _p.getInt('hints') ?? 3;
    haptics = _p.getBool('haptics') ?? true;
    strictLift = _p.getBool('strictLift') ?? false;
    reducedMotion = _p.getBool('reducedMotion') ?? false;
    onboarded = _p.getBool('onboarded') ?? false;
    apiUrl = _p.getString('apiUrl') ?? defaultApi;
    nickname = _p.getString('nickname') ?? 'Player';
    token = _p.getString('token');
    deviceId = _p.getString('deviceId') ?? _newId();
    await _p.setString('deviceId', deviceId);
    streak = _p.getInt('streak') ?? 0;
    lastPlayDay = _p.getString('lastPlayDay') ?? '';
    bestTimeAttack = _p.getInt('bestTimeAttack') ?? 0;
    bestEndless = _p.getInt('bestEndless') ?? 0;
    dailyBest = (jsonDecode(_p.getString('dailyBest') ?? '{}') as Map).map((k, v) => MapEntry(k as String, (v as num).toInt()));
    unlocked = (jsonDecode(_p.getString('unlocked') ?? '{}') as Map).cast<String, String>();
    pending = (jsonDecode(_p.getString('pending') ?? '[]') as List).cast<Map<String, dynamic>>();
    inProgress = (jsonDecode(_p.getString('inProgress') ?? '{}') as Map)
        .map((k, v) => MapEntry(k as String, (v as List).map((e) => (e as num).toInt()).toList()));
  }

  static String _newId() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  static String today() => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  // ---------------------------------------------------------------- derived
  int get levelsCompleted => progress.length;
  int get totalStars => progress.values.fold(0, (s, r) => s + r.stars);
  int get highestUnlocked {
    var n = 1;
    while (progress.containsKey(n) && n < levels.count) {
      n++;
    }
    return n;
  }

  bool isUnlocked(int level) => level == 1 || progress.containsKey(level - 1) || progress.containsKey(level);
  int get xp => totalStars * 10 + levelsCompleted * 5;
  int get playerLevel => 1 + xp ~/ 500;
  int completedIn(WorldInfo w) => progress.keys.where((k) => k >= w.first && k <= w.last).length;

  // ---------------------------------------------------------------- mutations
  Future<void> _save() async {
    await _p.setString('progress', jsonEncode(progress.map((k, v) => MapEntry('$k', [v.stars, v.bestMs]))));
    await _p.setInt('coins', coins);
    await _p.setInt('hints', hints);
    await _p.setInt('streak', streak);
    await _p.setString('lastPlayDay', lastPlayDay);
    await _p.setInt('bestTimeAttack', bestTimeAttack);
    await _p.setInt('bestEndless', bestEndless);
    await _p.setString('dailyBest', jsonEncode(dailyBest));
    await _p.setString('unlocked', jsonEncode(unlocked));
    await _p.setString('pending', jsonEncode(pending));
    await _p.setString('inProgress', jsonEncode(inProgress));
    notifyListeners();
  }

  void _touchStreak() {
    final t = today();
    if (lastPlayDay == t) return;
    final yesterday = DateTime.now().toUtc().subtract(const Duration(days: 1)).toIso8601String().substring(0, 10);
    streak = lastPlayDay == yesterday ? streak + 1 : 1;
    lastPlayDay = t;
  }

  static int starsFor(int hintsUsed) => hintsUsed <= 0 ? 3 : (hintsUsed == 1 ? 2 : 1);

  Future<CompletionOutcome> completeLevel(
      {required int level, required String puzzleId, required int seed, required List<int> route, required int ms, required int hintsUsed}) async {
    final stars = starsFor(hintsUsed);
    final prev = progress[level];
    final isNew = prev == null;
    progress[level] = LevelResult(max(stars, prev?.stars ?? 0), min(ms, prev?.bestMs ?? ms));
    final earned = isNew ? coinsPerLevel : 0;
    coins += earned;
    inProgress.remove(puzzleId);
    pending.add({
      'event_id': _newId(),
      'level_id': puzzleId,
      'puzzle_seed': seed,
      'route': route,
      'completion_time_ms': ms,
      'hints_used': hintsUsed,
      'ruleset_version': 1,
      'client_version': '1.0.0',
    });
    _touchStreak();
    final newly = _evaluateAchievements();
    await _save();
    return CompletionOutcome(isNew, progress[level]!.stars, earned, newly);
  }

  Future<List<Achievement>> recordDaily(String date, int ms) async {
    final prev = dailyBest[date];
    dailyBest[date] = prev == null ? ms : min(prev, ms);
    if (prev == null) coins += 25;
    _touchStreak();
    final newly = _evaluateAchievements();
    await _save();
    return newly;
  }

  Future<List<Achievement>> recordTimeAttack(int solved) async {
    bestTimeAttack = max(bestTimeAttack, solved);
    coins += solved * 2;
    final newly = _evaluateAchievements(timeAttackRun: solved);
    await _save();
    return newly;
  }

  Future<void> recordEndless(int solved) async {
    bestEndless = max(bestEndless, solved);
    await _save();
  }

  /// Spend a free hint, or coins if none are left. Returns false if unaffordable.
  Future<bool> spendHint() async {
    if (hints > 0) {
      hints--;
    } else if (coins >= hintCost) {
      coins -= hintCost;
    } else {
      return false;
    }
    await _save();
    return true;
  }

  Future<void> saveInProgress(String puzzleId, List<int> route) async {
    if (route.length < 2) {
      inProgress.remove(puzzleId);
    } else {
      inProgress[puzzleId] = route;
    }
    await _p.setString('inProgress', jsonEncode(inProgress));
  }

  List<Achievement> _evaluateAchievements({int timeAttackRun = 0}) {
    final checks = <String, bool>{
      'first_connection': levelsCompleted >= 1,
      'perfect_brain': levelsCompleted >= 50,
      'puzzle_master': levelsCompleted >= 500,
      'grandmaster': levelsCompleted >= levels.count,
      'daily_champion': dailyBest.length >= 7,
      'speed_genius': timeAttackRun >= 10 || bestTimeAttack >= 10,
      'world_explorer': levels.worlds.any((w) => completedIn(w) == w.count),
    };
    final out = <Achievement>[];
    for (final a in achievements) {
      if (checks[a.code] == true && !unlocked.containsKey(a.code)) {
        unlocked[a.code] = DateTime.now().toUtc().toIso8601String();
        out.add(a);
      }
    }
    return out;
  }

  // ---------------------------------------------------------------- settings / sync state
  Future<void> setSetting(String key, bool value) async {
    switch (key) {
      case 'haptics':
        haptics = value;
      case 'strictLift':
        strictLift = value;
      case 'reducedMotion':
        reducedMotion = value;
      case 'onboarded':
        onboarded = value;
    }
    await _p.setBool(key, value);
    notifyListeners();
  }

  Future<void> setApiUrl(String url) async {
    apiUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    token = null;
    await _p.setString('apiUrl', apiUrl);
    await _p.remove('token');
    notifyListeners();
  }

  Future<void> setAuth(String newToken, String nick) async {
    token = newToken;
    nickname = nick;
    await _p.setString('token', newToken);
    await _p.setString('nickname', nick);
    notifyListeners();
  }

  Future<void> setNickname(String nick) async {
    nickname = nick;
    await _p.setString('nickname', nick);
    notifyListeners();
  }

  Future<void> removePending(Set<String> eventIds) async {
    pending.removeWhere((e) => eventIds.contains(e['event_id']));
    await _p.setString('pending', jsonEncode(pending));
    notifyListeners();
  }
}
