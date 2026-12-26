import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../utils/app_strings.dart';
import '../../features/analytics/presentation/analytics_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/crew/presentation/crew_screen.dart';
import '../../features/issues/presentation/feed_screen.dart';
import '../../features/issues/presentation/issue_detail_screen.dart';
import '../../features/issues/presentation/offline_drafts_screen.dart';
import '../../features/issues/presentation/report_screen.dart';
import '../../features/map/presentation/map_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';

/// App navigation powered by `go_router` (supports deep links like `/issues/42`).
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const HomeShell(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, __) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/report',
        builder: (_, __) => const ReportScreen(),
      ),
      GoRoute(
        path: '/drafts',
        builder: (_, __) => const OfflineDraftsScreen(),
      ),
      GoRoute(
        path: '/issues/:id',
        builder: (_, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return IssueDetailScreen(issueId: id);
        },
      ),
    ],
  );
});

/// Bottom navigation shell switching between Feed, Map, (My Jobs for staff),
/// Stats, and Profile — plus the floating "+ Report Issue" button.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);

    // Show a helpful banner if the 60-minute JWT expired.
    if (auth.sessionExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(authProvider.notifier).clearSessionExpiredBanner();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Session expired. Please sign in again.'),
            action: SnackBarAction(
              label: s.signIn,
              onPressed: () => context.push('/login'),
            ),
          ),
        );
      });
    }

    final showCrew = auth.isStaff;
    final screens = <Widget>[
      const FeedScreen(),
      const MapScreen(),
      if (showCrew) const CrewScreen(),
      const AnalyticsScreen(),
      const ProfileScreen(),
    ];

    final destinations = <NavigationDestination>[
      NavigationDestination(
        icon: const Icon(Icons.list_alt_outlined),
        selectedIcon: const Icon(Icons.list_alt_rounded),
        label: s.communityFeed.split(' ').first,
      ),
      NavigationDestination(
        icon: const Icon(Icons.map_outlined),
        selectedIcon: const Icon(Icons.map_rounded),
        label: s.mapTab,
      ),
      if (showCrew)
        NavigationDestination(
          icon: const Icon(Icons.engineering_outlined),
          selectedIcon: const Icon(Icons.engineering_rounded),
          label: s.crewTab,
        ),
      NavigationDestination(
        icon: const Icon(Icons.bar_chart_outlined),
        selectedIcon: const Icon(Icons.bar_chart_rounded),
        label: s.analyticsTab,
      ),
      NavigationDestination(
        icon: const Icon(Icons.person_outline_rounded),
        selectedIcon: const Icon(Icons.person_rounded),
        label: s.profileTab,
      ),
    ];

    final safeIndex = _tabIndex.clamp(0, screens.length - 1);

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: screens),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/report'),
        icon: const Icon(Icons.add_a_photo_rounded),
        label: Text(s.reportNewIssue),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: destinations,
      ),
    );
  }
}
