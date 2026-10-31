import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/game_ui.dart';
import 'block_blast_splash.dart';
import '../features/home/home_screen.dart';
import '../features/levels/journey_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/daily_reward/reward_screen.dart';
import '../features/gameplay/domain/puzzle.dart';
import '../features/gameplay/presentation/game_screen.dart';
import '../features/gameplay/presentation/result_screen.dart';
import '../features/progress/progress.dart';

final initialRouteProvider = Provider<String>((ref) => '/splash');

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.watch(initialRouteProvider),
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, state) => SplashScreen(
          english: ref.read(progressProvider).localeCode == 'en',
        ),
      ),
      GoRoute(path: '/', builder: (_, state) => const HomeScreen()),
      GoRoute(path: '/journey', builder: (_, state) => const JourneyScreen()),
      GoRoute(path: '/settings', builder: (_, state) => const SettingsScreen()),
      GoRoute(path: '/shop', redirect: (_, state) => '/'),
      GoRoute(path: '/collection', redirect: (_, state) => '/'),
      GoRoute(path: '/reward', builder: (_, state) => const RewardScreen()),
      GoRoute(
        path: '/game/:mode/:level',
        redirect: (_, state) {
          final level = int.tryParse(state.pathParameters['level'] ?? '');
          final mode = state.pathParameters['mode'];
          if (!GameMode.values.any((m) => m.name == mode) ||
              level == null ||
              level < 1 ||
              level > 120) {
            return '/';
          }
          if (mode == 'journey' &&
              state.uri.queryParameters['timed'] != '1' &&
              level > 1 &&
              !ref
                  .read(progressProvider)
                  .levelStars
                  .containsKey('${level - 1}')) {
            return '/journey';
          }
          return null;
        },
        builder: (_, state) => GameScreen(
          key: ValueKey(state.uri.toString()),
          mode: GameMode.values.byName(state.pathParameters['mode']!),
          level: int.parse(state.pathParameters['level']!),
          fresh: state.uri.queryParameters['fresh'] == '1',
          timed: state.uri.queryParameters['timed'] == '1',
        ),
      ),
      GoRoute(
        path: '/result',
        builder: (_, state) => ResultScreen(
          result: state.extra is GameResult ? state.extra as GameResult : null,
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class YerlestirApp extends ConsumerWidget {
  const YerlestirApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Yerleştir!',
    debugShowCheckedModeBanner: false,
    routerConfig: ref.watch(routerProvider),
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: blue),
      scaffoldBackgroundColor: const Color(0xff9edffc),
      fontFamily: 'Arial',
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: Color(0xfffff2dc)),
      snackBarTheme: const SnackBarThemeData(backgroundColor: ink),
    ),
  );
}
