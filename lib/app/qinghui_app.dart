import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/qh_theme.dart';
import 'app_preferences.dart';
import 'router.dart';

class QinghuiApp extends ConsumerWidget {
  const QinghuiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    return MaterialApp.router(
      title: '清辉清单',
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      theme: QhTheme.light(palette: preferences.palette),
      darkTheme: QhTheme.dark(palette: preferences.palette),
      themeMode: preferences.themeMode,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final systemFactor = media.textScaler.scale(16) / 16;
        return MediaQuery(
          data: media.copyWith(
            textScaler: TextScaler.linear(
              systemFactor * preferences.textSize.scale,
            ),
          ),
          child: child!,
        );
      },
    );
  }
}
