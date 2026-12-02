import 'package:flutter/material.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const ChanakyaNitiApp());
}

/// "100 Chanakya Niti" app ka mool dhaancha.
class ChanakyaNitiApp extends StatelessWidget {
  const ChanakyaNitiApp({super.key});

  static const Color _saffron = Color(0xFFB4531A);
  static const Color _cream = Color(0xFFFFF6E5);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '100 Chanakya Niti',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _saffron,
          surface: _cream,
        ),
        scaffoldBackgroundColor: _cream,
        appBarTheme: const AppBarTheme(
          backgroundColor: _saffron,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
        cardTheme: const CardThemeData(
          color: Colors.white,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}
