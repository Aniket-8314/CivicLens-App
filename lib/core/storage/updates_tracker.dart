import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../features/issues/models/issue_models.dart';

class StatusChangeItem {
  final int issueId;
  final String title;
  final String oldStatus;
  final String newStatus;
  final String detectedAt;

  const StatusChangeItem({
    required this.issueId,
    required this.title,
    required this.oldStatus,
    required this.newStatus,
    required this.detectedAt,
  });

  Map<String, dynamic> toJson() => {
        'issue_id': issueId,
        'title': title,
        'old_status': oldStatus,
        'new_status': newStatus,
        'detected_at': detectedAt,
      };

  factory StatusChangeItem.fromJson(Map<String, dynamic> json) => StatusChangeItem(
        issueId: (json['issue_id'] as num?)?.toInt() ?? 0,
        title: (json['title'] as String?) ?? 'Issue',
        oldStatus: (json['old_status'] as String?) ?? '',
        newStatus: (json['new_status'] as String?) ?? '',
        detectedAt: (json['detected_at'] as String?) ?? DateTime.now().toIso8601String(),
      );
}

/// Tracks issue status changes locally using SharedPreferences so the in-app
/// Updates Bell works immediately with ZERO backend changes.
class UpdatesTrackerService {
  static const _keyStatusMap = 'updates_last_seen_statuses';
  static const _keyEvents = 'updates_recent_changes';
  static const _keyUnread = 'updates_unread_count';

  static Future<int> detectChanges(
    SharedPreferences prefs,
    List<IssueModel> freshIssues, {
    int? currentUserId,
  }) async {
    final prevRaw = prefs.getString(_keyStatusMap);
    final prevMap = <String, String>{};
    if (prevRaw != null) {
      try {
        final decoded = jsonDecode(prevRaw) as Map<String, dynamic>;
        decoded.forEach((k, v) => prevMap[k] = v.toString());
      } catch (_) {}
    }

    final existingEvents = getEvents(prefs).toList();
    var added = 0;

    for (final issue in freshIssues) {
      final key = '${issue.id}';
      final oldStatus = prevMap[key];
      prevMap[key] = issue.status;

      // Only record transitions on issues the user cares about (reported/upvoted)
      // or when they have already seen that issue before.
      final relevant =
          issue.hasUpvoted || (currentUserId != null && issue.reporterId == currentUserId);
      if (oldStatus != null && oldStatus != issue.status && (relevant || prevRaw != null)) {
        existingEvents.insert(
          0,
          StatusChangeItem(
            issueId: issue.id,
            title: issue.title,
            oldStatus: oldStatus,
            newStatus: issue.status,
            detectedAt: DateTime.now().toIso8601String(),
          ),
        );
        added++;
      }
    }

    await prefs.setString(_keyStatusMap, jsonEncode(prevMap));
    if (added > 0) {
      final trimmed = existingEvents.take(25).toList();
      await prefs.setString(
        _keyEvents,
        jsonEncode(trimmed.map((e) => e.toJson()).toList()),
      );
      final unread = (prefs.getInt(_keyUnread) ?? 0) + added;
      await prefs.setInt(_keyUnread, unread);
    }
    return getUnreadCount(prefs);
  }

  static List<StatusChangeItem> getEvents(SharedPreferences prefs) {
    final raw = prefs.getString(_keyEvents);
    if (raw == null) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map(StatusChangeItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static int getUnreadCount(SharedPreferences prefs) => prefs.getInt(_keyUnread) ?? 0;

  static Future<void> markAllRead(SharedPreferences prefs) async {
    await prefs.setInt(_keyUnread, 0);
  }
}
