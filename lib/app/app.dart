import 'package:custom_tracker/app/shell.dart';
import 'package:flutter/material.dart';

class App extends StatelessWidget {
  const App({super.key});

  static const _seed = Colors.lightBlue;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Calory Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _seed,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const AppShell(),
    );
  }
}
