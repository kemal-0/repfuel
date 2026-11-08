import 'dart:async';

import 'package:custom_tracker/app/shell.dart';
import 'package:custom_tracker/app/theme_controller.dart';
import 'package:custom_tracker/shared/home_widgets.dart';
import 'package:flutter/material.dart';

class App extends StatefulWidget {
  const App({super.key});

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
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themes,
      builder: (context, _) => MaterialApp(
        title: 'Calory Tracker',
        debugShowCheckedModeBanner: false,
        theme: _themes.palette.theme(Brightness.light),
        darkTheme: _themes.palette.theme(Brightness.dark),
        themeMode: _themes.themeMode,
        home: const AppShell(),
      ),
    );
  }
}
