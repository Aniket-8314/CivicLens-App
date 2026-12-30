import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_config.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/location_utils.dart';
import '../../issues/data/issues_repository.dart';
import '../../issues/models/issue_models.dart';
import '../providers/map_focus_provider.dart';
import 'widgets/place_search_bar.dart';
import 'widgets/user_location_marker.dart';

/// Interactive clustered OpenStreetMap view with smooth animated camera glide,
/// pulsing blue "My Location" dot, and OpenStreetMap place search bar.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen>
    with TickerProviderStateMixin {
  final _mapController = MapController();
  AnimationController? _cameraAnim;
  List<IssueModel> _issues = [];
  String? _categoryFilter;
  LatLng? _searchedPin;
  LatLng? _myLocation;
  int? _focusedIssueId;
  int _lastHandledNonce = -1;
  DateTime? _lastFetchedAt;
  bool _locating = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadIssues().then((_) => _consumePendingFocus());
  }

  void _consumePendingFocus() {
    final req = ref.read(mapFocusProvider);
    if (req == null || req.nonce == _lastHandledNonce || !mounted) return;
    _lastHandledNonce = req.nonce;
    final issue = req.issue;

    // Make sure the issue is visible even if a category filter was active or it wasn't loaded yet.
    setState(() {
      _categoryFilter = null;
      _focusedIssueId = issue.id;
      if (!_issues.any((i) => i.id == issue.id)) {
        _issues = [issue, ..._issues];
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _animatedMove(LatLng(issue.latitude, issue.longitude), 17);
      ref.read(mapFocusProvider.notifier).clear();
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted && _focusedIssueId == issue.id) {
          _showIssueSheet(issue);
        }
      });
    });
  }

  @override
  void dispose() {
    _cameraAnim?.dispose();
    super.dispose();
  }

  /// Smoothly glides the map camera to [dest] and [destZoom] using easeInOutCubic.
  void _animatedMove(LatLng dest, double destZoom) {
    _cameraAnim?.dispose();
    final camera = _mapController.camera;
    final latTween = Tween<double>(begin: camera.center.latitude, end: dest.latitude);
    final lngTween = Tween<double>(begin: camera.center.longitude, end: dest.longitude);
    final zoomTween = Tween<double>(begin: camera.zoom, end: destZoom);

    final controller = AnimationController(
      duration: const Duration(milliseconds: 650),
      vsync: this,
    );
    _cameraAnim = controller;

    final curve = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);
    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(curve), lngTween.evaluate(curve)),
        zoomTween.evaluate(curve),
      );
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed || status == AnimationStatus.dismissed) {
        controller.dispose();
        if (_cameraAnim == controller) _cameraAnim = null;
      }
    });
    controller.forward();
  }

  Future<void> _loadIssues({bool force = false}) async {
    if (!force &&
        _issues.isNotEmpty &&
        _lastFetchedAt != null &&
        DateTime.now().difference(_lastFetchedAt!) < const Duration(seconds: 60)) {
      return;
    }
    setState(() => _loading = true);
    try {
      final list = await ref.read(issuesRepositoryProvider).fetchIssues(
            limit: 100,
            category: _categoryFilter,
            sort: 'priority',
          );
      if (mounted) {
        setState(() {
          _issues = list;
          _lastFetchedAt = DateTime.now();
        });
      }
    } catch (_) {
      final cached = await ref.read(issuesRepositoryProvider).loadCachedIssues();
      if (mounted) setState(() => _issues = cached);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _centerOnMe() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final loc = await LocationUtils.getCurrentLocation(reverseGeocode: false);
      final target = LatLng(loc.latitude, loc.longitude);
      if (!mounted) return;
      setState(() => _myLocation = target);
      _animatedMove(target, 16);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showIssueSheet(IssueModel issue) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${issue.category} • ${issue.status}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.statusColor(issue.status),
              ),
            ),
            const SizedBox(height: 6),
            Text(issue.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(issue.description, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/issues/${issue.id}');
                },
                child: const Text('View Full Details'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);

    ref.listen<MapFocusRequest?>(mapFocusProvider, (_, next) {
      if (next != null) _consumePendingFocus();
    });

    final markers = _issues
        .map(
          (issue) {
            final isFocused = _focusedIssueId == issue.id;
            return Marker(
              point: LatLng(issue.latitude, issue.longitude),
              width: isFocused ? 54 : 38,
              height: isFocused ? 54 : 38,
              child: GestureDetector(
                onTap: () {
                  setState(() => _focusedIssueId = issue.id);
                  _showIssueSheet(issue);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  decoration: BoxDecoration(
                    color: AppTheme.statusColor(issue.status),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white,
                      width: isFocused ? 3.5 : 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        blurRadius: isFocused ? 14 : 6,
                        spreadRadius: isFocused ? 3 : 0,
                        color: isFocused
                            ? AppTheme.accentBlue.withValues(alpha: 0.65)
                            : Colors.black26,
                      ),
                    ],
                  ),
                  child: Icon(
                    AppTheme.categoryIcon(issue.category),
                    color: Colors.white,
                    size: isFocused ? 24 : 18,
                  ),
                ),
              ),
            );
          },
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.mapTab),
        actions: [
          IconButton(
            tooltip: s.useMyLocation,
            icon: _locating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _myLocation != null
                        ? Icons.my_location_rounded
                        : Icons.location_searching_rounded,
                    color: _myLocation != null ? AppTheme.accentBlue : null,
                  ),
            onPressed: _locating ? null : _centerOnMe,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _loadIssues(force: true),
          ),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: const MapOptions(
              initialCenter: LatLng(AppConfig.defaultLat, AppConfig.defaultLng),
              initialZoom: 13,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: AppConfig.androidPackageId,
              ),
              MarkerClusterLayerWidget(
                options: MarkerClusterLayerOptions(
                  maxClusterRadius: 45,
                  size: const Size(42, 42),
                  markers: markers,
                  builder: (context, clusterMarkers) => Container(
                    decoration: const BoxDecoration(
                      color: AppTheme.primarySlate,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '${clusterMarkers.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_myLocation != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _myLocation!,
                      width: 56,
                      height: 56,
                      child: const UserLocationMarker(),
                    ),
                  ],
                ),
              if (_searchedPin != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _searchedPin!,
                      width: 44,
                      height: 44,
                      child: const Icon(
                        Icons.location_pin,
                        color: AppTheme.accentBlue,
                        size: 42,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlaceSearchBar(
                  onPlaceSelected: (place) {
                    final target = LatLng(place.latitude, place.longitude);
                    setState(() => _searchedPin = target);
                    _animatedMove(target, 15.5);
                  },
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      FilterChip(
                        label: const Text('All'),
                        selected: _categoryFilter == null,
                        onSelected: (_) {
                          setState(() => _categoryFilter = null);
                          _loadIssues(force: true);
                        },
                      ),
                      const SizedBox(width: 6),
                      ...kIssueCategories.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(cat),
                            selected: _categoryFilter == cat,
                            onSelected: (sel) {
                              setState(() => _categoryFilter = sel ? cat : null);
                              _loadIssues(force: true);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Floating quick "My Location" button for effortless thumb access
          Positioned(
            right: 14,
            bottom: 92,
            child: FloatingActionButton.small(
              heroTag: 'map_my_location_fab',
              backgroundColor: Theme.of(context).cardColor,
              foregroundColor: _myLocation != null ? AppTheme.accentBlue : null,
              onPressed: _locating ? null : _centerOnMe,
              child: _locating
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
            ),
          ),
          if (_loading)
            const Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
