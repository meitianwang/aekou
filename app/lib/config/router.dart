import 'package:go_router/go_router.dart';
import '../screens/player/player_screen.dart';
import '../screens/library/library_screen.dart';
import '../screens/targets/target_library_screen.dart';
import '../screens/studio/studio_screen.dart';
import '../screens/works/works_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/shell/app_shell.dart';

final router = GoRouter(
  initialLocation: '/works',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(path: '/player', builder: (_, _) => const PlayerScreen()),
        GoRoute(path: '/library', builder: (_, _) => const LibraryScreen()),
        GoRoute(
          path: '/targets',
          builder: (_, _) => const TargetLibraryScreen(),
        ),
        GoRoute(path: '/studio', builder: (_, _) => const StudioScreen()),
        GoRoute(path: '/works', builder: (_, _) => const WorksScreen()),
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      ],
    ),
  ],
);
