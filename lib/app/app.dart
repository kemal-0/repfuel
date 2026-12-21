import 'dart:async';

import 'package:custom_tracker/app/shell.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/features/setup/setup_page.dart';
import 'package:custom_tracker/shared/data/server_sync.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:flutter/material.dart';

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class App extends StatefulWidget {
  const App({super.key, this.setupDone = true});

  final bool setupDone;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  static final _themes = ThemeController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _themes.refresh();
      unawaited(HomeWidgets.sync());
    } else if (state == AppLifecycleState.paused) {
      unawaited(ServerSync.instance.syncIfChanged());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themes,
      builder: (context, _) => MaterialApp(
        title: 'Repfuel',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const _AppScrollBehavior(),
        theme: _themes.palette.theme(Brightness.light),
        darkTheme: _themes.palette.theme(Brightness.dark),
        themeMode: _themes.themeMode,
        home: widget.setupDone ? const AppShell() : const SetupPage(),
      ),
    );
  }
}
