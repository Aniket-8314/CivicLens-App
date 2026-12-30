import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/location_utils.dart';
import '../../auth/providers/auth_provider.dart';
import '../../issues/data/issues_repository.dart';
import '../../issues/models/issue_models.dart';
import '../../issues/presentation/widgets/issue_card.dart';
import '../../map/providers/map_focus_provider.dart';

/// Field Worker & Authority workspace showing issues assigned to the user
/// (`GET /issues/fetch?assigned_to_me=true`), sorted by Priority / SLA.
class CrewScreen extends ConsumerStatefulWidget {
  const CrewScreen({super.key});

  @override
  ConsumerState<CrewScreen> createState() => _CrewScreenState();
}

class _CrewScreenState extends ConsumerState<CrewScreen> {
  List<IssueModel> _jobs = [];
  bool _loading = true;
  bool _sortByNearest = false;
  double? _myLat;
  double? _myLng;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!ref.read(authProvider).isLoggedIn) {
      setState(() {
        _loading = false;
        _jobs = [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref.read(issuesRepositoryProvider).fetchIssues(
            assignedToMe: true,
            limit: 50,
            sort: 'priority',
          );
      if (mounted) setState(() => _jobs = list);
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleNearestSort() async {
    if (_sortByNearest) {
      setState(() => _sortByNearest = false);
      return;
    }
    try {
      final loc = await LocationUtils.getCurrentLocation(reverseGeocode: false);
      if (!mounted) return;
      setState(() {
        _myLat = loc.latitude;
        _myLng = loc.longitude;
        _sortByNearest = true;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  double? _dist(IssueModel i) => (_myLat != null && _myLng != null)
      ? LocationUtils.distanceMeters(_myLat!, _myLng!, i.latitude, i.longitude)
      : null;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);

    final overdueCount = _jobs.where((j) => j.isOverdue).length;
    final dueSoonCount = _jobs.where((j) {
      if (j.status == 'Resolved' || j.slaDueAt == null || j.isOverdue) return false;
      final diff = j.slaDueAt!.toUtc().difference(DateTime.now().toUtc());
      return diff.inHours >= 0 && diff.inHours <= 6;
    }).length;

    final displayedJobs = List<IssueModel>.from(_jobs);
    if (_sortByNearest && _myLat != null && _myLng != null) {
      displayedJobs.sort((a, b) => (_dist(a) ?? 9e9).compareTo(_dist(b) ?? 9e9));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.crewTab),
        actions: [
          IconButton(
            tooltip: _sortByNearest ? 'Sort by Priority' : 'Nearest Job First',
            icon: Icon(
              Icons.near_me_rounded,
              color: _sortByNearest ? AppTheme.accentBlue : null,
            ),
            onPressed: _toggleNearestSort,
          ),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: !auth.isLoggedIn
          ? Center(
              child: ElevatedButton(
                onPressed: () => context.push('/login'),
                child: Text(s.signIn),
              ),
            )
          : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : _jobs.isEmpty
                      ? const Center(child: Text('No issues are currently assigned to you.'))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              if (overdueCount > 0 || dueSoonCount > 0)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: AppTheme.dangerRed.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: AppTheme.dangerRed.withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.alarm_rounded,
                                          size: 18, color: AppTheme.dangerRed),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '$overdueCount overdue • $dueSoonCount due within 6h',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                            color: AppTheme.dangerRed,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ...displayedJobs.map(
                                (issue) => IssueCard(
                                  issue: issue,
                                  distanceMeters: _dist(issue),
                                  onTap: () async {
                                    await context.push('/issues/${issue.id}');
                                    _load();
                                  },
                                  onUpvote: () async {
                                    final updated = await ref
                                        .read(issuesRepositoryProvider)
                                        .toggleUpvote(issue.id);
                                    setState(() {
                                      final i = _jobs.indexWhere((x) => x.id == updated.id);
                                      if (i != -1) _jobs[i] = updated;
                                    });
                                  },
                                  onShowOnMap: () => ref
                                      .read(mapFocusProvider.notifier)
                                      .focusIssue(issue),
                                ),
                              ),
                            ],
                          ),
                        ),
    );
  }
}
