import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

class DailyTrendPoint {
  final String date;
  final int submitted;
  final int resolved;

  const DailyTrendPoint({
    required this.date,
    required this.submitted,
    required this.resolved,
  });

  factory DailyTrendPoint.fromJson(Map<String, dynamic> json) => DailyTrendPoint(
        date: (json['date'] as String?) ?? '',
        submitted: (json['submitted'] as num?)?.toInt() ?? 0,
        resolved: (json['resolved'] as num?)?.toInt() ?? 0,
      );
}

class AnalyticsSummary {
  final int total;
  final Map<String, int> byStatus;
  final Map<String, int> byCategory;
  final double avgResolutionHours;
  final double slaCompliancePct;
  final int overdueCount;
  final List<DailyTrendPoint> dailyTrends;

  const AnalyticsSummary({
    required this.total,
    required this.byStatus,
    required this.byCategory,
    required this.avgResolutionHours,
    required this.slaCompliancePct,
    required this.overdueCount,
    required this.dailyTrends,
  });

  int get pendingCount =>
      (byStatus['Reported'] ?? 0) +
      (byStatus['Acknowledged'] ?? 0) +
      (byStatus['In Progress'] ?? 0) +
      (byStatus['Reopened'] ?? 0);

  int get resolvedCount => byStatus['Resolved'] ?? 0;

  factory AnalyticsSummary.fromJson(Map<String, dynamic> json) {
    Map<String, int> parseCountMap(Object? raw) {
      if (raw is! Map) return {};
      return raw.map((k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0));
    }

    final trendsRaw = (json['daily_trends'] as List?) ?? const [];
    return AnalyticsSummary(
      total: (json['total'] as num?)?.toInt() ?? 0,
      byStatus: parseCountMap(json['by_status']),
      byCategory: parseCountMap(json['by_category']),
      avgResolutionHours: (json['avg_resolution_hours'] as num?)?.toDouble() ?? 0.0,
      slaCompliancePct: (json['sla_compliance_pct'] as num?)?.toDouble() ?? 100.0,
      overdueCount: (json['overdue_count'] as num?)?.toInt() ?? 0,
      dailyTrends: trendsRaw
          .whereType<Map<String, dynamic>>()
          .map(DailyTrendPoint.fromJson)
          .toList(),
    );
  }
}

class WeeklyDigest {
  final int periodDays;
  final int totalNew;
  final int resolvedCount;
  final List<String> topLandmarks;
  final String summary;
  final String aiProvider;

  const WeeklyDigest({
    required this.periodDays,
    required this.totalNew,
    required this.resolvedCount,
    required this.topLandmarks,
    required this.summary,
    required this.aiProvider,
  });

  factory WeeklyDigest.fromJson(Map<String, dynamic> json) => WeeklyDigest(
        periodDays: (json['period_days'] as num?)?.toInt() ?? 7,
        totalNew: (json['total_new'] as num?)?.toInt() ?? 0,
        resolvedCount: (json['resolved_count'] as num?)?.toInt() ?? 0,
        topLandmarks: ((json['top_landmarks'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        summary: (json['summary'] as String?) ?? '',
        aiProvider: (json['ai_provider'] as String?) ?? 'automated',
      );
}

class AnalyticsRepository {
  final Dio _dio;
  AnalyticsRepository(this._dio);

  Future<AnalyticsSummary> fetchSummary() async {
    final res = await _dio.get('/analytics/summary');
    return AnalyticsSummary.fromJson(res.data as Map<String, dynamic>);
  }

  Future<WeeklyDigest> fetchWeeklyDigest() async {
    final res = await _dio.get('/analytics/weekly-digest');
    return WeeklyDigest.fromJson(res.data as Map<String, dynamic>);
  }
}

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(ref.watch(dioProvider));
});
