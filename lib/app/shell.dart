import 'dart:async';

import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/features/diary/diary_page.dart';
import 'package:custom_tracker/features/profile/profile_page.dart';
import 'package:custom_tracker/features/statistics/statistics_page.dart';
import 'package:custom_tracker/features/training/training_page.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _pages = [
    DiaryPage(),
    TrainingPage(),
    StatisticsPage(),
    ProfilePage(),
  ];

  int _selectedIndex = 0;
  StreamSubscription<Uri?>? _widgetClicks;

  @override
  void initState() {
    super.initState();
    _listenToWidgets();
  }

  @override
  void dispose() {
    _widgetClicks?.cancel();
    super.dispose();
  }

  Future<void> _listenToWidgets() async {
    try {
      _widgetClicks = HomeWidget.widgetClicked.listen(
        _openFromWidget,
        onError: (Object _) {},
      );
      _openFromWidget(await HomeWidget.initiallyLaunchedFromHomeWidget());
    } catch (_) {}
  }

  void _openFromWidget(Uri? uri) {
    final tab = switch (uri?.host) {
      'diary' => diaryTab,
      'training' => trainingTab,
      _ => null,
    };
    if (tab == null || !mounted || WorkoutPage.active) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _selectedIndex = tab);
    activeTab.value = tab;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() {
            _selectedIndex = index;
          });
          activeTab.value = index;
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: Icon(Icons.book),
            label: 'Diary',
          ),
          NavigationDestination(
            icon: Icon(Icons.fitness_center_outlined),
            selectedIcon: Icon(Icons.fitness_center),
            label: 'Training',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics),
            label: 'Stats',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
