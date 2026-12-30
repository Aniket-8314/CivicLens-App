import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../storage/camera_recovery.dart';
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
import '../../features/map/providers/map_focus_provider.dart';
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
  final Set<String> _visitedTabs = {'feed'};
  bool _checkedLostCapture = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkLostCameraCapture());
  }

  /// If Android killed CivicLens for low memory while the system Camera app was
  /// open, recover the captured photo + form state and return the user straight
  /// back to the screen they were on.
  Future<void> _checkLostCameraCapture() async {
    if (_checkedLostCapture || !mounted) return;
    _checkedLostCapture = true;
    final prefs = ref.read(sharedPreferencesProvider);
    final recovered = await CameraRecovery.recoverLostCapture(prefs);
    if (recovered == null || !mounted) return;

    ref.read(recoveredCameraProvider.notifier).state = recovered;
    if (recovered.target == 'issue_detail') {
      final issueId = (recovered.formState['issue_id'] as num?)?.toInt();
      if (issueId != null && issueId > 0) {
        context.push('/issues/$issueId');
        return;
      }
    }
    context.push('/report');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);

    // Switch straight to the inbuilt Map tab whenever "Show on Map" is tapped.
    ref.listen<MapFocusRequest?>(mapFocusProvider, (_, next) {
      if (next != null && mounted) {
        setState(() {
          _tabIndex = 1; // Map tab index
          _visitedTabs.add('map');
        });
      }
    });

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
    final tabKeys = <String>[
      'feed',
      'map',
      if (showCrew) 'crew',
      'analytics',
      'profile',
    ];
    final safeIndex = _tabIndex.clamp(0, tabKeys.length - 1);
    _visitedTabs.add(tabKeys[safeIndex]);

    Widget buildTab(String key) {
      // Lazy-load tabs only after the user taps them once (cuts startup API burst!).
      // KeyedSubtree gives every tab a permanent identity so adding/removing the
      // staff "My Jobs" tab on login/logout never collides GlobalKeys or Elements.
      if (!_visitedTabs.contains(key)) {
        return KeyedSubtree(
          key: ValueKey('tab_placeholder_$key'),
          child: const SizedBox.shrink(),
        );
      }
      final Widget child;
      switch (key) {
        case 'feed':
          child = const FeedScreen();
          break;
        case 'map':
          child = const MapScreen();
          break;
        case 'crew':
          child = const CrewScreen();
          break;
        case 'analytics':
          child = const AnalyticsScreen();
          break;
        case 'profile':
        default:
          child = const ProfileScreen();
          break;
      }
      return KeyedSubtree(key: ValueKey('tab_$key'), child: child);
    }

    final screens = tabKeys.map(buildTab).toList();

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

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: screens),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/report'),
        icon: const Icon(Icons.add_a_photo_rounded),
        label: Text(s.reportNewIssue),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (idx) => setState(() {
          _tabIndex = idx;
          _visitedTabs.add(tabKeys[idx.clamp(0, tabKeys.length - 1)]);
        }),
        destinations: destinations,
      ),
    );
  }
}
