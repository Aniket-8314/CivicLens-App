import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/issues_repository.dart';
import '../models/issue_models.dart';
import 'widgets/issue_card.dart';

/// Community Issue Feed screen with:
/// - Search, category chips, status filter, sort selector (`upvotes` / `priority` / `newest`)
/// - Pagination ("Load More") + Pull-to-refresh
/// - Offline draft banner & auto-sync when connectivity returns
/// - Cached offline viewing if server is unreachable
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key});

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  List<IssueModel> _issues = [];
  int _draftCount = 0;
  String? _selectedCategory;
  String? _selectedStatus;
  String _sort = 'priority';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _showingOfflineCache = false;
  bool _syncing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
    _loadDraftCount();
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _draftCount > 0 && !_syncing) {
        _syncDrafts();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _connSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDraftCount() async {
    final drafts = await ref.read(issuesRepositoryProvider).getOfflineDrafts();
    if (mounted) setState(() => _draftCount = drafts.length);
  }

  Future<void> _syncDrafts() async {
    setState(() => _syncing = true);
    final isLoggedIn = ref.read(authProvider).isLoggedIn;
    final synced =
        await ref.read(issuesRepositoryProvider).syncOfflineDrafts(isLoggedIn: isLoggedIn);
    await _loadDraftCount();
    if (mounted) {
      setState(() => _syncing = false);
      if (synced > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Synced $synced offline draft(s)!')),
        );
        _loadInitial();
      }
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
      _showingOfflineCache = false;
    });
    try {
      final items = await ref.read(issuesRepositoryProvider).fetchIssues(
            skip: 0,
            limit: AppConfig.pageSize,
            category: _selectedCategory,
            status: _selectedStatus,
            search: _searchCtrl.text,
            sort: _sort,
          );
      if (mounted) {
        setState(() {
          _issues = items;
          _hasMore = items.length >= AppConfig.pageSize;
        });
      }
    } catch (e) {
      final cached = await ref.read(issuesRepositoryProvider).loadCachedIssues();
      if (mounted) {
        if (cached.isNotEmpty) {
          setState(() {
            _issues = cached;
            _showingOfflineCache = true;
            _hasMore = false;
          });
        } else {
          setState(() => _error = parseApiError(e));
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final more = await ref.read(issuesRepositoryProvider).fetchIssues(
            skip: _issues.length,
            limit: AppConfig.pageSize,
            category: _selectedCategory,
            status: _selectedStatus,
            search: _searchCtrl.text,
            sort: _sort,
          );
      if (mounted) {
        setState(() {
          _issues.addAll(more);
          _hasMore = more.length >= AppConfig.pageSize;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parseApiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _toggleUpvote(IssueModel issue) async {
    if (!ref.read(authProvider).isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to upvote issues.')),
      );
      context.push('/login');
      return;
    }
    try {
      final updated = await ref.read(issuesRepositoryProvider).toggleUpvote(issue.id);
      setState(() {
        final idx = _issues.indexWhere((i) => i.id == updated.id);
        if (idx != -1) _issues[idx] = updated;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parseApiError(e))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.appName,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort_rounded),
            tooltip: 'Sort',
            onSelected: (value) {
              setState(() => _sort = value);
              _loadInitial();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'priority', child: Text('Sort by Priority')),
              PopupMenuItem(value: 'upvotes', child: Text('Sort by Upvotes')),
              PopupMenuItem(value: 'newest', child: Text('Sort by Newest')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              _loadDraftCount();
              _loadInitial();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadDraftCount();
          await _loadInitial();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            if (_showingOfflineCache)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.warningAmber.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.cloud_off_rounded, size: 18, color: AppTheme.warningAmber),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline mode: showing cached issues.',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            if (_draftCount > 0)
              Card(
                color: AppTheme.accentBlue.withOpacity(0.08),
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined, color: AppTheme.accentBlue),
                  title: Text('$_draftCount offline draft(s) waiting'),
                  subtitle: const Text('Tap to sync now'),
                  trailing: _syncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : TextButton(
                          onPressed: _syncDrafts,
                          child: Text(s.syncDrafts),
                        ),
                  onTap: () async {
                    await context.push('/drafts');
                    _loadDraftCount();
                  },
                ),
              ),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: s.searchPlaceholder,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadInitial();
                        },
                      ),
              ),
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _loadInitial);
              },
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('All'),
                    selected: _selectedCategory == null,
                    onSelected: (_) {
                      setState(() => _selectedCategory = null);
                      _loadInitial();
                    },
                  ),
                  const SizedBox(width: 6),
                  ...kIssueCategories.map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        avatar: Icon(AppTheme.categoryIcon(cat), size: 16),
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        onSelected: (selected) {
                          setState(() => _selectedCategory = selected ? cat : null);
                          _loadInitial();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: kIssueStatuses
                    .map(
                      (st) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(st, style: const TextStyle(fontSize: 12)),
                          selected: _selectedStatus == st,
                          onSelected: (selected) {
                            setState(() => _selectedStatus = selected ? st : null);
                            _loadInitial();
                          },
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _loadInitial, child: const Text('Retry')),
                  ],
                ),
              )
            else if (_issues.isEmpty)
              Padding(
                padding: const EdgeInsets.all(48),
                child: Center(child: Text(s.noMatchingIssues)),
              )
            else ...[
              ..._issues.map(
                (issue) => IssueCard(
                  issue: issue,
                  onTap: () async {
                    await context.push('/issues/${issue.id}');
                    _loadInitial();
                  },
                  onUpvote: () => _toggleUpvote(issue),
                ),
              ),
              if (_hasMore)
                Center(
                  child: OutlinedButton(
                    onPressed: _loadingMore ? null : _loadMore,
                    child: _loadingMore
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(s.loadMore),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
