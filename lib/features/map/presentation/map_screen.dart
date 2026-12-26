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
import 'widgets/place_search_bar.dart';

/// Interactive clustered OpenStreetMap view (Flutter equivalent of `MapWidget.jsx`).
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final _mapController = MapController();
  List<IssueModel> _issues = [];
  String? _categoryFilter;
  LatLng? _searchedPin;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadIssues();
  }

  Future<void> _loadIssues() async {
    setState(() => _loading = true);
    try {
      final list = await ref.read(issuesRepositoryProvider).fetchIssues(
            limit: 100,
            category: _categoryFilter,
            sort: 'priority',
          );
      if (mounted) setState(() => _issues = list);
    } catch (_) {
      final cached = await ref.read(issuesRepositoryProvider).loadCachedIssues();
      if (mounted) setState(() => _issues = cached);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _centerOnMe() async {
    try {
      final loc = await LocationUtils.getCurrentLocation(reverseGeocode: false);
      _mapController.move(LatLng(loc.latitude, loc.longitude), 15);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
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

    final markers = _issues
        .map(
          (issue) => Marker(
            point: LatLng(issue.latitude, issue.longitude),
            width: 38,
            height: 38,
            child: GestureDetector(
              onTap: () => _showIssueSheet(issue),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.statusColor(issue.status),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
                ),
                child: Icon(
                  AppTheme.categoryIcon(issue.category),
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.mapTab),
        actions: [
          IconButton(icon: const Icon(Icons.my_location_rounded), onPressed: _centerOnMe),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loadIssues),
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
                    _mapController.move(target, 15);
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
                          _loadIssues();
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
                              _loadIssues();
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
          if (_loading)
            const Positioned(
              bottom: 16,
              left: 0,
              right: 0,
              child: Center(child: Card(child: Padding(padding: EdgeInsets.all(10), child: CircularProgressIndicator()))),
            ),
        ],
      ),
    );
  }
}
