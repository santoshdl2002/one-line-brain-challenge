import 'package:flutter/material.dart';

import '../../app_services.dart';

import '../challenge/challenge_screen.dart';
import '../leaderboard/leaderboard_screen.dart';
import '../levels/levels_screen.dart';
import '../profile/profile_screen.dart';
import 'home_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !store.onboarded) showHowToPlay(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onOpenTab: (i) => setState(() => tab = i)),
      const LevelsScreen(),
      const ChallengeScreen(),
      const LeaderboardScreen(),
      const ProfileScreen(),
    ];
    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => tab = 0);
      },
      child: Scaffold(
        body: IndexedStack(index: tab, children: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'Levels'),
            NavigationDestination(icon: Icon(Icons.bolt_rounded), label: 'Challenge'),
            NavigationDestination(icon: Icon(Icons.leaderboard_rounded), label: 'Rankings'),
            NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Profile'),
          ],
        ),
      ),
    );
  }
}
