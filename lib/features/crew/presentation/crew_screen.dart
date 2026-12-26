import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/app_strings.dart';
import '../../auth/providers/auth_provider.dart';
import '../../issues/data/issues_repository.dart';
import '../../issues/models/issue_models.dart';
import '../../issues/presentation/widgets/issue_card.dart';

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

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.crewTab),
        actions: [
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
                            children: _jobs
                                .map(
                                  (issue) => IssueCard(
                                    issue: issue,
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
                                  ),
                                )
                                .toList(),
                          ),
                        ),
    );
  }
}
