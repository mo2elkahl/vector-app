import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'ui/editor_screen.dart';
import 'ui/khattat_theme.dart';

void main() {
  runApp(const KhattatApp());
}

/// خطاط: Illustrator-like vector drawing for Android.
/// v0.2.0 — Arabic RTL interface ported from the polished web prototype.
class KhattatApp extends StatelessWidget {
  const KhattatApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'خطاط',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: KhattatTheme.theme,
      home: const EditorScreen(),
    );
  }
}
