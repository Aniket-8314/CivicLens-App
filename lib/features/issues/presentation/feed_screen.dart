import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/updates_tracker.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/location_utils.dart';
import '../../../core/widgets/issue_card_skeleton.dart';
import '../../auth/providers/auth_provider.dart';
import '../../map/providers/map_focus_provider.dart';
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
  final _scrollCtrl = ScrollController();
  final _speech = SpeechToText();
  Timer? _debounce;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  List<IssueModel> _issues = [];
  int _draftCount = 0;
  int _unreadUpdates = 0;
  String? _selectedCategory;
  String? _selectedStatus;
  bool _myReportsOnly = false;
  bool _urgentOnly = false;
  bool _listeningSearch = false;
  double? _radiusMeters; // null = All, 1000 = 1 km, 5000 = 5 km
  double? _userLat;
  double? _userLng;
  String _sort = 'priority';
  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _showingOfflineCache = false;
  bool _syncing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _unreadUpdates = UpdatesTrackerService.getUnreadCount(
      ref.read(sharedPreferencesProvider),
    );
    _scrollCtrl.addListener(_onScroll);
    _loadCacheThenRefresh();
    _loadDraftCount();
    _connSub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _draftCount > 0 && !_syncing) {
        _syncDrafts();
      }
    });
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 320 &&
        !_loadingMore &&
        !_loading &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _toggleSearchVoice() async {
    if (_listeningSearch) {
      await _speech.stop();
      setState(() => _listeningSearch = false);
      return;
    }
    final ready = await _speech.initialize();
    if (!ready || !mounted) return;
    final langCode = ref.read(appSettingsProvider).languageCode;
    setState(() => _listeningSearch = true);
    await _speech.listen(
      localeId: langCode == 'hi' ? 'hi_IN' : 'en_IN',
      onResult: (res) {
        if (!mounted) return;
        _searchCtrl.text = res.recognizedWords;
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 350), _loadInitial);
        if (res.finalResult) setState(() => _listeningSearch = false);
      },
    );
  }

  Future<void> _openUpdatesSheet() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final events = UpdatesTrackerService.getEvents(prefs);
    await UpdatesTrackerService.markAllRead(prefs);
    if (mounted) setState(() => _unreadUpdates = 0);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Recent Status Updates',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text('No status changes detected yet. Pull to refresh anytime!'),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: events.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final ev = events[i];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.circle,
                          size: 12,
                          color: AppTheme.statusColor(ev.newStatus),
                        ),
                        title: Text(ev.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('#${ev.issueId}: ${ev.oldStatus} → ${ev.newStatus}'),
                        onTap: () {
                          Navigator.pop(context);
                          context.push('/issues/${ev.issueId}');
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _clearAllFilters() {
    HapticFeedback.lightImpact();
    _searchCtrl.clear();
    setState(() {
      _selectedCategory = null;
      _selectedStatus = null;
      _myReportsOnly = false;
      _urgentOnly = false;
      _radiusMeters = null;
    });
    _loadInitial();
  }

  /// Shows cached SQLite issues immediately (<50 ms) so the Feed never feels
  /// blank on launch, then silently refreshes fresh data from the server.
  Future<void> _loadCacheThenRefresh() async {
    final cached = await ref.read(issuesRepositoryProvider).loadCachedIssues();
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _issues = cached;
        _loading = false;
        _refreshing = true;
      });
    }
    await _loadInitial(silentIfHasData: cached.isNotEmpty);
  }

  @override
  void dispose() {
    _speech.stop();
    _scrollCtrl.dispose();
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

  Future<void> _loadInitial({bool silentIfHasData = false}) async {
    setState(() {
      if (!silentIfHasData || _issues.isEmpty) {
        _loading = true;
      } else {
        _refreshing = true;
      }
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
        final unread = await UpdatesTrackerService.detectChanges(
          ref.read(sharedPreferencesProvider),
          items,
          currentUserId: ref.read(authProvider).user?.id,
        );
        if (!mounted) return;
        setState(() {
          _issues = items;
          _hasMore = items.length >= AppConfig.pageSize;
          _unreadUpdates = unread;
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
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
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

  Future<void> _setRadiusFilter(double? meters) async {
    if (meters == null) {
      setState(() => _radiusMeters = null);
      return;
    }
    if (_userLat == null || _userLng == null) {
      try {
        final loc = await LocationUtils.getCurrentLocation(reverseGeocode: false);
        if (!mounted) return;
        setState(() {
          _userLat = loc.latitude;
          _userLng = loc.longitude;
          _radiusMeters = meters;
        });
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
          );
        }
      }
      return;
    }
    setState(() => _radiusMeters = meters);
  }

  double? _distanceFor(IssueModel issue) {
    if (_userLat == null || _userLng == null) return null;
    return LocationUtils.distanceMeters(_userLat!, _userLng!, issue.latitude, issue.longitude);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);

    final hasActiveFilters = _selectedCategory != null ||
        _selectedStatus != null ||
        _myReportsOnly ||
        _urgentOnly ||
        _radiusMeters != null ||
        _searchCtrl.text.trim().isNotEmpty;

    final visibleIssues = _issues.where((issue) {
      if (_myReportsOnly && (auth.user == null || issue.reporterId != auth.user!.id)) {
        return false;
      }
      if (_urgentOnly && issue.severity < 4 && !issue.isOverdue) {
        return false;
      }
      if (_radiusMeters != null) {
        final dist = _distanceFor(issue);
        if (dist != null && dist > _radiusMeters!) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icon/civiclens_logo.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              s.appName,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Status Updates',
            onPressed: _openUpdatesSheet,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_outlined),
                if (_unreadUpdates > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: AppTheme.dangerRed,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        _unreadUpdates > 9 ? '9+' : '$_unreadUpdates',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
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
          controller: _scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          children: [
            if (_refreshing)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                  child: LinearProgressIndicator(minHeight: 2.5),
                ),
              ),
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
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        _listeningSearch ? Icons.mic_rounded : Icons.mic_none_rounded,
                        color: _listeningSearch ? AppTheme.dangerRed : null,
                      ),
                      tooltip: 'Voice search',
                      onPressed: _toggleSearchVoice,
                    ),
                    if (_searchCtrl.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          _loadInitial();
                        },
                      ),
                  ],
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
                    avatar: const Icon(Icons.local_fire_department_outlined, size: 16),
                    label: const Text('Urgent', style: TextStyle(fontSize: 12)),
                    selected: _urgentOnly,
                    onSelected: (sel) {
                      HapticFeedback.lightImpact();
                      setState(() => _urgentOnly = sel);
                    },
                  ),
                  const SizedBox(width: 6),
                  if (hasActiveFilters) ...[
                    ActionChip(
                      avatar: const Icon(Icons.filter_alt_off_rounded, size: 15),
                      label: const Text('Clear all', style: TextStyle(fontSize: 12)),
                      onPressed: _clearAllFilters,
                    ),
                    const SizedBox(width: 6),
                  ],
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
                children: [
                  if (auth.isLoggedIn) ...[
                    FilterChip(
                      avatar: const Icon(Icons.person_pin_circle_outlined, size: 16),
                      label: Text(s.myReports, style: const TextStyle(fontSize: 12)),
                      selected: _myReportsOnly,
                      onSelected: (sel) => setState(() => _myReportsOnly = sel),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilterChip(
                    avatar: const Icon(Icons.near_me_outlined, size: 16),
                    label: Text('${s.nearMe} 1 km', style: const TextStyle(fontSize: 12)),
                    selected: _radiusMeters == 1000,
                    onSelected: (sel) => _setRadiusFilter(sel ? 1000 : null),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    avatar: const Icon(Icons.near_me_outlined, size: 16),
                    label: Text('${s.nearMe} 5 km', style: const TextStyle(fontSize: 12)),
                    selected: _radiusMeters == 5000,
                    onSelected: (sel) => _setRadiusFilter(sel ? 5000 : null),
                  ),
                  const SizedBox(width: 6),
                  ...kFilterIssueStatuses.map(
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
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const IssueCardSkeletonList(count: 4)
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _loadInitial, child: Text(s.retry)),
                  ],
                ),
              )
            else if (visibleIssues.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 20),
                child: Column(
                  children: [
                    Icon(
                      hasActiveFilters
                          ? Icons.search_off_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 48,
                      color: Theme.of(context).hintColor,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.noMatchingIssues,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    if (hasActiveFilters)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.filter_alt_off_rounded),
                        label: const Text('Clear Filters'),
                        onPressed: _clearAllFilters,
                      )
                    else
                      ElevatedButton.icon(
                        icon: const Icon(Icons.add_a_photo_rounded),
                        label: Text(s.reportNewIssue),
                        onPressed: () => context.push('/report'),
                      ),
                  ],
                ),
              )
            else ...[
              ...visibleIssues.map(
                (issue) => IssueCard(
                  issue: issue,
                  distanceMeters: _distanceFor(issue),
                  onTap: () async {
                    await context.push('/issues/${issue.id}');
                    _loadInitial();
                  },
                  onUpvote: () => _toggleUpvote(issue),
                  onShowOnMap: () =>
                      ref.read(mapFocusProvider.notifier).focusIssue(issue),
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
