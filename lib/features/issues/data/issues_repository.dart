import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../models/issue_models.dart';

final issuesRepositoryProvider = Provider<IssuesRepository>((ref) {
  return IssuesRepository(ref.watch(dioProvider), AppDatabase.instance);
});

/// Connects directly to your shared FastAPI `/issues/*` endpoints and uses
/// SQLite purely for offline caching and the offline report draft queue.
class IssuesRepository {
  final Dio _dio;
  final AppDatabase _db;

  IssuesRepository(this._dio, this._db);

  Future<List<IssueModel>> fetchIssues({
    int skip = 0,
    int limit = AppConfig.pageSize,
    String? category,
    String? status,
    String? search,
    String sort = 'upvotes',
    bool assignedToMe = false,
  }) async {
    final res = await _dio.get('/issues/fetch', queryParameters: {
      'skip': skip,
      'limit': limit,
      if (category != null && category.isNotEmpty) 'category': category,
      if (status != null && status.isNotEmpty) 'status': status,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      'sort': sort,
      if (assignedToMe) 'assigned_to_me': true,
    });
    final list = (res.data as List?) ?? const [];
    final issues = list
        .whereType<Map<String, dynamic>>()
        .map(IssueModel.fromJson)
        .toList();

    if (skip == 0 &&
        category == null &&
        status == null &&
        (search == null || search.isEmpty)) {
      await _cacheIssues(list.whereType<Map<String, dynamic>>().toList());
    }
    return issues;
  }

  Future<void> _cacheIssues(List<Map<String, dynamic>> rawList) async {
    try {
      final db = await _db.database;
      final batch = db.batch();
      final now = DateTime.now().toIso8601String();
      for (final item in rawList.take(40)) {
        final id = (item['id'] as num?)?.toInt();
        if (id == null) continue;
        batch.insert(
          'cached_issues',
          {'issue_id': id, 'payload_json': jsonEncode(item), 'updated_at': now},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } catch (_) {}
  }

  Future<List<IssueModel>> loadCachedIssues() async {
    final db = await _db.database;
    final rows = await db.query(
      'cached_issues',
      orderBy: 'updated_at DESC',
      limit: 40,
    );
    return rows
        .map((r) => IssueModel.fromJson(
              jsonDecode(r['payload_json'] as String) as Map<String, dynamic>,
            ))
        .toList();
  }

  Future<IssueModel> fetchSingleIssue(int issueId) async {
    final res = await _dio.get('/issues/$issueId');
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<AiAnalyzeResult> analyzePreview({
    required String title,
    required String description,
    required String landmark,
    File? imageFile,
  }) async {
    final formData = FormData.fromMap({
      'title': title,
      'description': description,
      'landmark': landmark,
      if (imageFile != null)
        'file': await MultipartFile.fromFile(
          imageFile.path,
          filename: p.basename(imageFile.path),
        ),
    });
    final res = await _dio.post('/issues/analyze-preview', data: formData);
    return AiAnalyzeResult.fromJson(res.data as Map<String, dynamic>);
  }

  Future<String> uploadImage(File imageFile) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        imageFile.path,
        filename: p.basename(imageFile.path),
      ),
    });
    final res = await _dio.post('/issues/upload-image', data: formData);
    return (res.data as Map<String, dynamic>)['image_url'] as String;
  }

  Future<List<DuplicateCandidate>> checkDuplicates({
    required String title,
    required String description,
    required String category,
    required double latitude,
    required double longitude,
    double radiusMeters = AppConfig.duplicateRadiusMeters,
  }) async {
    final res = await _dio.post('/issues/check-duplicates', data: {
      'title': title,
      'description': description,
      'category': category,
      'latitude': latitude,
      'longitude': longitude,
      'radius_meters': radiusMeters,
    });
    final raw = ((res.data as Map<String, dynamic>)['duplicates'] as List?) ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(DuplicateCandidate.fromJson)
        .toList();
  }

  Future<IssueModel> createIssue({
    required String title,
    required String description,
    required String category,
    required int severity,
    required String locationContext,
    required double latitude,
    required double longitude,
    String? landmark,
    String? reporterContact,
    String? imageUrl,
  }) async {
    final res = await _dio.post('/issues/create', data: {
      'title': title.trim(),
      'description': description.trim(),
      'category': category,
      'severity': severity,
      'location_context': locationContext,
      'landmark': (landmark != null && landmark.trim().isNotEmpty) ? landmark.trim() : null,
      'reporter_contact': (reporterContact != null && reporterContact.trim().isNotEmpty)
          ? reporterContact.trim()
          : null,
      'latitude': latitude,
      'longitude': longitude,
      'image_url': imageUrl,
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> toggleUpvote(int issueId) async {
    final res = await _dio.post('/issues/$issueId/upvote');
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> updateStatus({
    required int issueId,
    required String status,
    String? note,
    String? proofImageUrl,
  }) async {
    final res = await _dio.patch('/issues/$issueId/status', data: {
      'status': status,
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      if (proofImageUrl != null) 'proof_image_url': proofImageUrl,
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> assignCrew({
    required int issueId,
    required List<int> workerIds,
    int? supervisingAuthorityId,
  }) async {
    final res = await _dio.patch('/issues/$issueId/assign', data: {
      'assigned_worker_ids': workerIds,
      if (supervisingAuthorityId != null)
        'supervising_authority_id': supervisingAuthorityId,
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> confirmFix(int issueId, {String? note}) async {
    final res = await _dio.post('/issues/$issueId/confirm-fix', data: {
      'note': note?.trim(),
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> reopenIssue(int issueId, {String? note}) async {
    final res = await _dio.post('/issues/$issueId/reopen', data: {
      'note': note?.trim(),
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<IssueModel> withdrawIssue(int issueId, {String? note}) async {
    final res = await _dio.post('/issues/$issueId/withdraw', data: {
      if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    });
    return IssueModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<void> deleteIssue(int issueId) async {
    await _dio.delete('/issues/$issueId');
  }

  Future<List<TimelineEventModel>> fetchTimeline(int issueId) async {
    final res = await _dio.get('/issues/$issueId/timeline');
    final list = (res.data as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(TimelineEventModel.fromJson)
        .toList();
  }

  Future<List<CommentModel>> fetchComments(int issueId) async {
    final res = await _dio.get('/issues/$issueId/comments');
    final list = (res.data as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(CommentModel.fromJson)
        .toList();
  }

  Future<CommentModel> addComment(int issueId, String content) async {
    final res = await _dio.post('/issues/$issueId/comments', data: {
      'content': content.trim(),
    });
    return CommentModel.fromJson(res.data as Map<String, dynamic>);
  }

  Future<File> downloadCsvReport() async {
    final dir = await getTemporaryDirectory();
    final filePath = p.join(dir.path, 'civiclens-issues.csv');
    await _dio.download('/issues/export/csv', filePath);
    return File(filePath);
  }

  // ---------------- Offline SQLite Draft Queue ----------------

  Future<int> saveOfflineDraft(OfflineDraft draft) async {
    final db = await _db.database;
    return db.insert('offline_drafts', draft.toDbMap());
  }

  Future<List<OfflineDraft>> getOfflineDrafts() async {
    final db = await _db.database;
    final rows = await db.query('offline_drafts', orderBy: 'id DESC');
    return rows.map(OfflineDraft.fromDbMap).toList();
  }

  Future<void> deleteOfflineDraft(int id) async {
    final db = await _db.database;
    await db.delete('offline_drafts', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateOfflineDraft(OfflineDraft draft) async {
    if (draft.id == null) return;
    final db = await _db.database;
    await db.update(
      'offline_drafts',
      draft.toDbMap(),
      where: 'id = ?',
      whereArgs: [draft.id],
    );
  }

  Future<void> markDraftError(int id, String errorMessage) async {
    final db = await _db.database;
    await db.update(
      'offline_drafts',
      {'status': 'failed', 'last_error': errorMessage},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> syncOfflineDrafts({required bool isLoggedIn}) async {
    final drafts = await getOfflineDrafts();
    var syncedCount = 0;

    for (final draft in drafts) {
      if (draft.id == null) continue;
      try {
        String? uploadedUrl;
        if (isLoggedIn && draft.localImagePath != null) {
          final file = File(draft.localImagePath!);
          if (await file.exists()) {
            uploadedUrl = await uploadImage(file);
          }
        }
        await createIssue(
          title: draft.title,
          description: draft.description,
          category: draft.category,
          severity: draft.severity,
          locationContext: draft.locationContext,
          landmark: draft.landmark,
          reporterContact: draft.reporterContact,
          latitude: draft.latitude,
          longitude: draft.longitude,
          imageUrl: uploadedUrl,
        );
        await deleteOfflineDraft(draft.id!);
        syncedCount++;
      } catch (e) {
        await markDraftError(draft.id!, parseApiError(e));
      }
    }
    return syncedCount;
  }
}
