import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_services.dart' as app;
import 'core/theme.dart';
import 'features/home/home_screen.dart';
import 'features/home/home_shell.dart';
import 'services/api.dart';
import 'services/level_repository.dart';
import 'services/store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const OneLineApp());
}

class OneLineApp extends StatelessWidget {
  const OneLineApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'One Line – Brain Challenge',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const SplashScreen(),
      );
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  String? error;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final started = DateTime.now();
      app.levels = LevelRepository();
      await app.levels.load();
      app.store = AppStore(app.levels);
      await app.store.load();
      app.api = Api(app.store);
      app.syncQuietly();
      final wait = const Duration(milliseconds: 900) - DateTime.now().difference(started);
      if (!wait.isNegative) await Future.delayed(wait);
      if (!mounted) return;
      await Navigator.pushReplacement(context, PageRouteBuilder(
        pageBuilder: (_, __, ___) => const HomeShell(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Background(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 120, height: 120, child: CustomPaint(painter: LogoPainter())),
            const SizedBox(height: 16),
            const Text('ONE LINE', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: 2)),
            const Text('BRAIN CHALLENGE', style: TextStyle(color: AppColors.neon, letterSpacing: 4, fontWeight: FontWeight.w700)),
            const SizedBox(height: 24),
            if (error != null) Text(error!, style: const TextStyle(color: AppColors.error)) else const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
          ]),
        ),
      ),
    );
  }
}

