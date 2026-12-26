import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/location_utils.dart';
import '../../auth/providers/auth_provider.dart';
import '../../map/presentation/widgets/place_search_bar.dart';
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

class _ReportScreenState extends ConsumerState<ReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _mapController = MapController();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _speech = SpeechToText();

  String _category = 'Road';
  int _severity = 3;
  String _locationContext = 'General';
  LatLng? _pin;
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
  void dispose() {
    _speech.stop();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _landmarkCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final picked = await ImagePicker().pickImage(source: source);
    if (picked == null) return;
    try {
      final compressed = await ImageUtils.compressAndStripExif(
        File(picked.path),
        savePermanently: true, // Safe if saved offline!
      );
      setState(() {
        _imageFile = compressed;
        _error = null;
      });
      if (ref.read(authProvider).isLoggedIn) {
        await _runAiDetect();
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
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
      setState(() {
        _pin = LatLng(loc.latitude, loc.longitude);
        if (_landmarkCtrl.text.trim().isEmpty && loc.suggestedLandmark != null) {
          _landmarkCtrl.text = loc.suggestedLandmark!;
        }
      });
      _mapController.move(LatLng(loc.latitude, loc.longitude), 15);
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
                _mapController.move(target, 15);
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
