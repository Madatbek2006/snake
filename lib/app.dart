import 'package:flutter/material.dart';

import 'theme.dart';
import 'ui/home_page.dart';

class SnakeApp extends StatelessWidget {
  const SnakeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Snake 3D',
      debugShowCheckedModeBanner: false,
      // Мультяшный день карты классики: светлая схема, шрифт Rubik.
      theme: ThemeData(
        brightness: Brightness.light,
        scaffoldBackgroundColor: kBg,
        fontFamily: 'Rubik',
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kSkyTop,
          brightness: Brightness.light,
        ),
      ),
      home: const HomePage(),
    );
  }
}
