import 'dart:async';

import 'package:custom_tracker/app/active_tab.dart';
import 'package:custom_tracker/app/coach_marks.dart';
import 'package:custom_tracker/features/diary/diary_page.dart';
import 'package:custom_tracker/features/profile/profile_page.dart';
import 'package:custom_tracker/features/statistics/statistics_page.dart';
import 'package:custom_tracker/features/training/training_page.dart';
import 'package:custom_tracker/features/training/workout_page.dart';
import 'package:custom_tracker/shared/changelog.dart';
import 'package:custom_tracker/shared/update_checker.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, this.showIntro = false});

  final bool showIntro;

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
  final _tabKeys = List.generate(4, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    _listenToWidgets();
    coachMarkRequests.addListener(_showIntro);
    if (widget.showIntro) {
      Changelog.markSeen();
      WidgetsBinding.instance.addPostFrameCallback((_) => _showIntro());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Changelog.showIfUpdated(context);
        if (mounted) await UpdateChecker.checkInBackground(context);
      });
    }
  }

  @override
  void dispose() {
    coachMarkRequests.removeListener(_showIntro);
    CoachMarks.dismiss();
    _widgetClicks?.cancel();
    super.dispose();
  }

  void _showIntro() {
    if (!mounted) return;
    CoachMarks.show(context, [
      CoachStep(
        _tabKeys[0],
        'Diary',
        'Log meals and see your daily calories and protein.',
      ),
      CoachStep(
        _tabKeys[1],
        'Training',
        'Plan your split and log sets during workouts.',
      ),
      CoachStep(
        _tabKeys[2],
        'Stats',
        'Follow weight, nutrition and lifting progress over time.',
      ),
      CoachStep(
        _tabKeys[3],
        'Profile',
        'Change targets, units and AI settings, or back up your data.',
      ),
    ]);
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
    final navigator = Navigator.of(context);
    while (navigator.canPop()) {
      Route<dynamic>? top;
      navigator.popUntil((route) {
        top = route;
        return true;
      });
      if (top == null || top!.popDisposition == RoutePopDisposition.doNotPop) {
        return;
      }
      navigator.pop();
    }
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
        destinations: [
          NavigationDestination(
            key: _tabKeys[0],
            icon: const Icon(Icons.book_outlined),
            selectedIcon: const Icon(Icons.book),
            label: 'Diary',
          ),
          NavigationDestination(
            key: _tabKeys[1],
            icon: const Icon(Icons.fitness_center_outlined),
            selectedIcon: const Icon(Icons.fitness_center),
            label: 'Training',
          ),
          NavigationDestination(
            key: _tabKeys[2],
            icon: const Icon(Icons.analytics_outlined),
            selectedIcon: const Icon(Icons.analytics),
            label: 'Stats',
          ),
          NavigationDestination(
            key: _tabKeys[3],
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
