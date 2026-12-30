import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/camera_recovery.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/location_utils.dart';
import '../../auth/providers/auth_provider.dart';
import '../../map/presentation/widgets/place_search_bar.dart';
import '../../map/presentation/widgets/user_location_marker.dart';
import '../data/issues_repository.dart';
import '../models/issue_models.dart';

/// Smart Issue Reporting Screen:
/// - Camera / Gallery with automatic EXIF stripping & JPEG compression
/// - Voice-to-Report (English & Hindi speech-to-text)
/// - AI Auto-Detect (category, severity, suggested title)
/// - GPS capture + reverse-geocoded landmark + tap-on-map pin picker
/// - Nearby Duplicate Detection (250m) with 1-tap "Upvote Instead"
/// - Full SQLite offline draft persistence (including photo path!)
class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key});

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _mapController = MapController();
  AnimationController? _cameraAnim;
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _speech = SpeechToText();

  String _category = 'Road';
  int _severity = 3;
  String _locationContext = 'General';
  LatLng? _pin;
  LatLng? _myLocation;
  File? _imageFile;
  AiAnalyzeResult? _aiResult;
  List<DuplicateCandidate> _duplicates = [];

  bool _listening = false;
  bool _locating = false;
  bool _analyzing = false;
  bool _submitting = false;
  bool _showDuplicateWarning = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreRecoveredCameraIfAny());
  }

  Future<void> _restoreRecoveredCameraIfAny() async {
    final recovered = ref.read(recoveredCameraProvider);
    if (recovered == null || recovered.target != 'report' || !mounted) return;
    ref.read(recoveredCameraProvider.notifier).state = null;

    final data = recovered.formState;
    if (data.isNotEmpty) {
      _titleCtrl.text = (data['title'] as String?) ?? '';
      _descCtrl.text = (data['description'] as String?) ?? '';
      _landmarkCtrl.text = (data['landmark'] as String?) ?? '';
      _contactCtrl.text = (data['contact'] as String?) ?? '';
      _category = (data['category'] as String?) ?? _category;
      _severity = (data['severity'] as num?)?.toInt() ?? _severity;
      _locationContext = (data['location_context'] as String?) ?? _locationContext;
      final lat = (data['lat'] as num?)?.toDouble();
      final lng = (data['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _pin = LatLng(lat, lng);
        try {
          _mapController.move(_pin!, 16);
        } catch (_) {}
      }
    }
    await _processPickedPath(recovered.filePath, restoredFromKill: true);
  }

  @override
  void dispose() {
    _cameraAnim?.dispose();
    _speech.stop();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _landmarkCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  void _animatedMove(LatLng dest, double destZoom) {
    _cameraAnim?.dispose();
    final camera = _mapController.camera;
    final latTween = Tween<double>(begin: camera.center.latitude, end: dest.latitude);
    final lngTween = Tween<double>(begin: camera.center.longitude, end: dest.longitude);
    final zoomTween = Tween<double>(begin: camera.zoom, end: destZoom);

    final controller = AnimationController(
      duration: const Duration(milliseconds: 600),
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

  Future<void> _pickPhoto(ImageSource source) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await CameraRecovery.savePendingReport(
      prefs,
      title: _titleCtrl.text,
      description: _descCtrl.text,
      category: _category,
      severity: _severity,
      locationContext: _locationContext,
      landmark: _landmarkCtrl.text,
      contact: _contactCtrl.text,
      lat: _pin?.latitude,
      lng: _pin?.longitude,
    );

    XFile? picked;
    CameraRecovery.externalPickerActive = true;
    try {
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
    } finally {
      CameraRecovery.externalPickerActive = false;
      await CameraRecovery.clearPending(prefs);
    }

    if (picked == null || !mounted) return;
    await _processPickedPath(picked.path);
  }

  Future<void> _processPickedPath(String path, {bool restoredFromKill = false}) async {
    try {
      final compressed = await ImageUtils.compressAndStripExif(
        File(path),
        savePermanently: true, // Safe if saved offline!
      );
      if (!mounted) return;
      setState(() {
        _imageFile = compressed;
        _error = null;
      });
      if (restoredFromKill && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo restored — continue submitting your report.')),
        );
      }
      if (ref.read(authProvider).isLoggedIn) {
        await _runAiDetect();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _toggleVoiceInput() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final ready = await _speech.initialize();
    if (!ready) {
      setState(() => _error = 'Microphone / speech recognition unavailable.');
      return;
    }
    final langCode = ref.read(appSettingsProvider).languageCode;
    setState(() => _listening = true);
    await _speech.listen(
      localeId: langCode == 'hi' ? 'hi_IN' : 'en_IN',
      onResult: (res) {
        if (mounted) {
          setState(() {
            _descCtrl.text = res.recognizedWords;
            if (res.finalResult) _listening = false;
          });
        }
      },
    );
  }

  Future<void> _runAiDetect() async {
    if (!ref.read(authProvider).isLoggedIn) {
      setState(() => _error = 'Sign in to use AI Auto-Detect (requires auth on backend).');
      return;
    }
    setState(() {
      _analyzing = true;
      _error = null;
    });
    try {
      final result = await ref.read(issuesRepositoryProvider).analyzePreview(
            title: _titleCtrl.text,
            description: _descCtrl.text,
            landmark: _landmarkCtrl.text,
            imageFile: _imageFile,
          );
      setState(() {
        _category = result.category;
        _severity = result.severity;
        if (_titleCtrl.text.trim().isEmpty && result.suggestedTitle.isNotEmpty) {
          _titleCtrl.text = result.suggestedTitle;
        }
        _aiResult = result;
      });
    } catch (e) {
      setState(() => _error = parseApiError(e, fallback: 'AI suggestion unavailable.'));
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  Future<void> _useGps() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final loc = await LocationUtils.getCurrentLocation();
      final target = LatLng(loc.latitude, loc.longitude);
      setState(() {
        _pin = target;
        _myLocation = target;
        if (_landmarkCtrl.text.trim().isEmpty && loc.suggestedLandmark != null) {
          _landmarkCtrl.text = loc.suggestedLandmark!;
        }
      });
      _animatedMove(target, 16);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _saveAsOfflineDraft() async {
    final pin = _pin ?? const LatLng(AppConfig.defaultLat, AppConfig.defaultLng);
    await ref.read(issuesRepositoryProvider).saveOfflineDraft(
          OfflineDraft(
            title: _titleCtrl.text.trim(),
            description: _descCtrl.text.trim(),
            category: _category,
            severity: _severity,
            locationContext: _locationContext,
            landmark: _landmarkCtrl.text.trim().isEmpty ? null : _landmarkCtrl.text.trim(),
            reporterContact: _contactCtrl.text.trim().isEmpty ? null : _contactCtrl.text.trim(),
            latitude: pin.latitude,
            longitude: pin.longitude,
            localImagePath: _imageFile?.path,
            createdAt: DateTime.now().toIso8601String(),
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ref.read(appStringsProvider).saveOfflineDraft)),
      );
      context.pop();
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pin == null) {
      setState(() => _error = 'Tap "Use My GPS Location" or tap the map to pin the issue.');
      return;
    }

    final connectivity = await Connectivity().checkConnectivity();
    final isOffline = connectivity.every((r) => r == ConnectivityResult.none);
    if (isOffline) {
      await _saveAsOfflineDraft();
      return;
    }

    final repo = ref.read(issuesRepositoryProvider);

    if (!_showDuplicateWarning) {
      setState(() {
        _submitting = true;
        _error = null;
      });
      try {
        final dups = await repo.checkDuplicates(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          category: _category,
          latitude: _pin!.latitude,
          longitude: _pin!.longitude,
        );
        if (dups.isNotEmpty) {
          setState(() {
            _duplicates = dups;
            _showDuplicateWarning = true;
            _submitting = false;
          });
          return;
        }
      } catch (_) {
        // Continue to submission if duplicate check fails.
      }
    }

    setState(() => _submitting = true);
    try {
      String? uploadedUrl;
      if (_imageFile != null && ref.read(authProvider).isLoggedIn) {
        uploadedUrl = await repo.uploadImage(_imageFile!);
      }
      await repo.createIssue(
        title: _titleCtrl.text,
        description: _descCtrl.text,
        category: _category,
        severity: _severity,
        locationContext: _locationContext,
        landmark: _landmarkCtrl.text,
        reporterContact: ref.read(authProvider).isLoggedIn ? null : _contactCtrl.text,
        latitude: _pin!.latitude,
        longitude: _pin!.longitude,
        imageUrl: uploadedUrl,
      );
      if (mounted) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Issue reported successfully!')),
        );
        context.pop();
      }
    } catch (e) {
      // Save safely to SQLite if the request failed due to network loss.
      if (parseApiError(e).contains('No internet')) {
        await _saveAsOfflineDraft();
      } else {
        setState(() => _error = parseApiError(e));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isLoggedIn = ref.watch(authProvider).isLoggedIn;

    return Scaffold(
      appBar: AppBar(title: Text(s.reportNewIssue)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.dangerRed.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(_error!, style: const TextStyle(color: AppTheme.dangerRed)),
              ),
              const SizedBox(height: 12),
            ],
            if (_imageFile != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.file(_imageFile!, height: 180, fit: BoxFit.cover),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: Text(s.camera),
                    onPressed: () => _pickPhoto(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(s.gallery),
                    onPressed: () => _pickPhoto(ImageSource.gallery),
                  ),
                ),
              ],
            ),
            if (!isLoggedIn)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Tip: Sign in to upload photos & use AI Auto-Detect (guests can still report anonymously).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _titleCtrl,
              decoration: InputDecoration(labelText: s.issueTitle),
              validator: (v) =>
                  (v == null || v.trim().length < 3) ? 'Enter a short title' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: s.description,
                suffixIcon: IconButton(
                  tooltip: s.voiceToReport,
                  icon: Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded),
                  color: _listening ? AppTheme.dangerRed : null,
                  onPressed: _toggleVoiceInput,
                ),
              ),
              validator: (v) =>
                  (v == null || v.trim().length < 5) ? 'Describe the issue' : null,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: _analyzing
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_rounded),
              label: Text(s.aiAutoDetect),
              onPressed: _analyzing ? null : _runAiDetect,
            ),
            if (_aiResult != null) ...[
              const SizedBox(height: 8),
              Card(
                color: AppTheme.accentBlue.withOpacity(0.08),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'AI (${_aiResult!.aiProvider}): ${_aiResult!.reasoning}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: kIssueCategories
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _category = v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _locationContext,
                    decoration: const InputDecoration(labelText: 'Nearby'),
                    items: kLocationContexts
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _locationContext = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text('Severity: $_severity / 5',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Expanded(
                  child: Slider(
                    value: _severity.toDouble(),
                    min: 1,
                    max: 5,
                    divisions: 4,
                    label: '$_severity',
                    onChanged: (v) => setState(() => _severity = v.round()),
                  ),
                ),
              ],
            ),
            TextFormField(
              controller: _landmarkCtrl,
              decoration: InputDecoration(labelText: s.landmark),
            ),
            if (!isLoggedIn) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _contactCtrl,
                decoration: const InputDecoration(
                  labelText: 'Optional Email for Status Updates',
                ),
              ),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              icon: _locating
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location_rounded),
              label: Text(s.useMyLocation),
              onPressed: _locating ? null : _useGps,
            ),
            const SizedBox(height: 10),
            PlaceSearchBar(
              hintText: 'Search place to drop pin...',
              onPlaceSelected: (place) {
                final target = LatLng(place.latitude, place.longitude);
                setState(() {
                  _pin = target;
                  if (_landmarkCtrl.text.trim().isEmpty) {
                    _landmarkCtrl.text = place.shortName;
                  }
                });
                _animatedMove(target, 15.5);
              },
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _pin ??
                        const LatLng(AppConfig.defaultLat, AppConfig.defaultLng),
                    initialZoom: 14,
                    onTap: (_, latLng) => setState(() => _pin = latLng),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: AppConfig.androidPackageId,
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
                    if (_pin != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _pin!,
                            width: 40,
                            height: 40,
                            child: const Icon(Icons.location_pin,
                                color: AppTheme.dangerRed, size: 38),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (_pin != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Pin: ${_pin!.latitude.toStringAsFixed(5)}, ${_pin!.longitude.toStringAsFixed(5)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            if (_showDuplicateWarning && _duplicates.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                color: AppTheme.warningAmber.withOpacity(0.12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Possible duplicate issue(s) found nearby:',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      ..._duplicates.map(
                        (d) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(d.issue.title),
                          subtitle: Text(
                            '${d.distanceMeters.round()}m away • ${(d.similarityScore * 100).round()}% match',
                          ),
                          trailing: TextButton(
                            onPressed: isLoggedIn
                                ? () async {
                                    await ref
                                        .read(issuesRepositoryProvider)
                                        .toggleUpvote(d.issue.id);
                                    if (mounted) context.pop();
                                  }
                                : null,
                            child: const Text('Upvote Instead'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_showDuplicateWarning ? 'Submit Anyway' : s.submitReport),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
