import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart' as shadcn;

import 'core/router/app_router.dart';
import 'core/theme/theme_provider.dart';

class BillFlowApp extends ConsumerWidget {
  const BillFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flutterThemeMode = ref.watch(themeProvider);
    final isDark = flutterThemeMode == ThemeMode.dark;

    final shadThemeMode = switch (flutterThemeMode) {
      ThemeMode.light => shadcn.ThemeMode.light,
      ThemeMode.dark => shadcn.ThemeMode.dark,
      ThemeMode.system => shadcn.ThemeMode.system,
    };

    return shadcn.ShadcnApp.router(
      title: 'BillFlow',
      debugShowCheckedModeBanner: false,
      materialTheme: ThemeData(
        brightness: isDark ? Brightness.dark : Brightness.light,
      ),
      theme: shadcn.ThemeData(
        colorScheme: shadcn.ColorSchemes.gray(shadcn.ThemeMode.light),
        radius: 0.5,
      ),
      darkTheme: shadcn.ThemeData(
        colorScheme: shadcn.ColorSchemes.gray(shadcn.ThemeMode.dark),
        radius: 0.5,
      ),
      themeMode: shadThemeMode,
      routerConfig: goRouter,
    );
  }
}
