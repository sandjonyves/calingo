import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'router.dart';
import 'theme.dart';

class CalingoApp extends StatefulWidget {
  const CalingoApp({super.key});

  @override
  State<CalingoApp> createState() => _CalingoAppState();
}

class _CalingoAppState extends State<CalingoApp> {
  late final GoRouter _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Calingo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: _router,
    );
  }
}
