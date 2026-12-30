import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds a photo + saved form state recovered from Android's `retrieveLostData()`
/// after the OS kills CivicLens in the background to free RAM for the Camera app.
class RecoveredCameraResult {
  final String target; // 'report' or 'issue_detail'
  final String filePath;
  final Map<String, dynamic> formState;

  const RecoveredCameraResult({
    required this.target,
    required this.filePath,
    required this.formState,
  });
}

final recoveredCameraProvider = StateProvider<RecoveredCameraResult?>((ref) => null);

/// Persists in-progress form state right before launching the external Camera or
/// Gallery so Android low-memory kills never send the user back to an empty Home screen.
class CameraRecovery {
  CameraRecovery._();

  static const _pendingKey = 'pending_camera_capture_v1';
  static const _maxAgeMinutes = 15;

  /// Guard read by `CivicLensApp.didChangeAppLifecycleState` so staff biometric
  /// lock doesn't trigger immediately while returning from the system camera.
  static bool externalPickerActive = false;

  static Future<void> savePendingReport(
    SharedPreferences prefs, {
    required String title,
    required String description,
    required String category,
    required int severity,
    required String locationContext,
    required String landmark,
    required String contact,
    double? lat,
    double? lng,
  }) async {
    await prefs.setString(
      _pendingKey,
      jsonEncode({
        'target': 'report',
        'saved_at': DateTime.now().toIso8601String(),
        'title': title,
        'description': description,
        'category': category,
        'severity': severity,
        'location_context': locationContext,
        'landmark': landmark,
        'contact': contact,
        if (lat != null) 'lat': lat,
        if (lng != null) 'lng': lng,
      }),
    );
  }

  static Future<void> savePendingIssueDetail(
    SharedPreferences prefs, {
    required int issueId,
    required String status,
    required String note,
  }) async {
    await prefs.setString(
      _pendingKey,
      jsonEncode({
        'target': 'issue_detail',
        'saved_at': DateTime.now().toIso8601String(),
        'issue_id': issueId,
        'status': status,
        'note': note,
      }),
    );
  }

  static Future<void> clearPending(SharedPreferences prefs) async {
    await prefs.remove(_pendingKey);
  }

  static Map<String, dynamic>? readPending(SharedPreferences prefs) {
    final raw = prefs.getString(_pendingKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final savedAt = DateTime.tryParse((decoded['saved_at'] as String?) ?? '');
      if (savedAt == null || DateTime.now().difference(savedAt).inMinutes > _maxAgeMinutes) {
        prefs.remove(_pendingKey);
        return null;
      }
      return decoded;
    } catch (_) {
      prefs.remove(_pendingKey);
      return null;
    }
  }

  /// Checks Android's `ImagePicker.retrieveLostData()` once after a cold restart
  /// caused by low memory while the system camera was open.
  static Future<RecoveredCameraResult?> recoverLostCapture(
    SharedPreferences prefs,
  ) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    final pending = readPending(prefs);
    try {
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty || response.file == null) {
        // Nothing lost — clear stale marker so future restarts stay clean.
        if (pending != null) await clearPending(prefs);
        return null;
      }
      final target = (pending?['target'] as String?) ?? 'report';
      await clearPending(prefs);
      return RecoveredCameraResult(
        target: target,
        filePath: response.file!.path,
        formState: pending ?? const {},
      );
    } catch (_) {
      return null;
    }
  }
}
