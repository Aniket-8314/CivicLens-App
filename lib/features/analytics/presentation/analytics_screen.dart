import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/widgets/slow_load_notice.dart';
import '../../auth/providers/auth_provider.dart';
import '../../issues/data/issues_repository.dart';
import '../data/analytics_repository.dart';

/// City Intelligence Analytics screen (Flutter equivalent of `Analytics.jsx`).
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  AnalyticsSummary? _summary;
  WeeklyDigest? _digest;
  bool _loading = true;
  bool _digestLoading = true;
  bool _exporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads fast SQL KPIs/charts first so the screen renders immediately,
  /// while the slower Gemini AI weekly digest finishes in the background.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _digestLoading = true;
      _error = null;
    });
    final repo = ref.read(analyticsRepositoryProvider);

    // Fire AI digest independently so it never blocks KPIs & charts.
    repo.fetchWeeklyDigest().then((digest) {
      if (mounted) {
        setState(() {
          _digest = digest;
          _digestLoading = false;
        });
      }
    }).catchError((_) {
      if (mounted) setState(() => _digestLoading = false);
    });

    try {
      final summary = await repo.fetchSummary();
      if (mounted) setState(() => _summary = summary);
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    try {
      final file = await ref.read(issuesRepositoryProvider).downloadCsvReport();
      await Share.shareXFiles([XFile(file.path)], text: 'CivicLens Issues Export (CSV)');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final isAuthority = ref.watch(authProvider).isAuthority;
    final summary = _summary;
    final digest = _digest;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.neighborhoodStats),
        actions: [
          if (isAuthority)
            IconButton(
              tooltip: s.exportCsv,
              icon: _exporting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
              onPressed: _exporting ? null : _exportCsv,
            ),
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: SlowLoadNotice())
          : _error != null || summary == null
              ? Center(child: Text(_error ?? 'No analytics available.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_digestLoading && digest == null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: const LinearGradient(
                              colors: [AppTheme.primarySlate, Color(0xFF1E3A8A)],
                            ),
                          ),
                          child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WEEKLY AUTHORITY DIGEST',
                                style: TextStyle(
                                  color: Color(0xFF93C5FD),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11,
                                  letterSpacing: 1,
                                ),
                              ),
                              SizedBox(height: 10),
                              LinearProgressIndicator(
                                backgroundColor: Colors.white24,
                                color: Color(0xFF93C5FD),
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Generating AI summary…',
                                style: TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ],
                          ),
                        )
                      else if (digest != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            gradient: const LinearGradient(
                              colors: [AppTheme.primarySlate, Color(0xFF1E3A8A)],
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    'WEEKLY AUTHORITY DIGEST',
                                    style: TextStyle(
                                      color: Color(0xFF93C5FD),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    digest.aiProvider.toUpperCase(),
                                    style: const TextStyle(color: Colors.white70, fontSize: 10),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                digest.summary,
                                style: const TextStyle(color: Colors.white, height: 1.4),
                              ),
                            ],
                          ),
                        ),
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.75,
                        children: [
                          _KpiCard(s.totalReports, '${summary.total}', AppTheme.accentBlue),
                          _KpiCard(s.pending, '${summary.pendingCount}', AppTheme.warningAmber),
                          _KpiCard(s.resolved, '${summary.resolvedCount}', AppTheme.successGreen),
                          _KpiCard(
                            s.avgResolution,
                            '${summary.avgResolutionHours}h',
                            AppTheme.infoIndigo,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.verified_user_outlined,
                              color: AppTheme.dangerRed),
                          title: Text('${s.slaCompliance}: ${summary.slaCompliancePct}%'),
                          subtitle: Text('${summary.overdueCount} ${s.overdue}'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _ChartCard(
                        title: 'Reports by Category',
                        child: SizedBox(
                          height: 200,
                          child: BarChart(
                            BarChartData(
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(),
                                rightTitles: const AxisTitles(),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (value, _) {
                                      final keys = summary.byCategory.keys.toList();
                                      final idx = value.toInt();
                                      if (idx < 0 || idx >= keys.length) return const SizedBox();
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(keys[idx], style: const TextStyle(fontSize: 11)),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: summary.byCategory.entries
                                  .toList()
                                  .asMap()
                                  .entries
                                  .map(
                                    (entry) => BarChartGroupData(
                                      x: entry.key,
                                      barRods: [
                                        BarChartRodData(
                                          toY: entry.value.value.toDouble(),
                                          width: 24,
                                          borderRadius: BorderRadius.circular(6),
                                          color: AppTheme.categoryColor(entry.value.key),
                                        ),
                                      ],
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      _ChartCard(
                        title: 'Status Breakdown',
                        child: SizedBox(
                          height: 200,
                          child: PieChart(
                            PieChartData(
                              sectionsSpace: 2,
                              centerSpaceRadius: 42,
                              sections: summary.byStatus.entries
                                  .map(
                                    (e) => PieChartSectionData(
                                      value: e.value.toDouble(),
                                      color: AppTheme.statusColor(e.key),
                                      title: '${e.key}\n${e.value}',
                                      radius: 56,
                                      titleStyle: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (summary.dailyTrends.isNotEmpty)
                        _ChartCard(
                          title: '7-Day Trend (Blue: Submitted, Green: Resolved)',
                          child: SizedBox(
                            height: 200,
                            child: LineChart(
                              LineChartData(
                                borderData: FlBorderData(show: false),
                                gridData: const FlGridData(show: true),
                                titlesData: FlTitlesData(
                                  topTitles: const AxisTitles(),
                                  rightTitles: const AxisTitles(),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      interval: 2,
                                      getTitlesWidget: (v, _) {
                                        final i = v.toInt();
                                        if (i < 0 || i >= summary.dailyTrends.length) {
                                          return const SizedBox();
                                        }
                                        return Text(
                                          summary.dailyTrends[i].date,
                                          style: const TextStyle(fontSize: 10),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                lineBarsData: [
                                  LineChartBarData(
                                    isCurved: true,
                                    color: AppTheme.accentBlue,
                                    barWidth: 3,
                                    spots: summary.dailyTrends
                                        .asMap()
                                        .entries
                                        .map((e) => FlSpot(
                                            e.key.toDouble(), e.value.submitted.toDouble()))
                                        .toList(),
                                  ),
                                  LineChartBarData(
                                    isCurved: true,
                                    color: AppTheme.successGreen,
                                    barWidth: 3,
                                    spots: summary.dailyTrends
                                        .asMap()
                                        .entries
                                        .map((e) => FlSpot(
                                            e.key.toDouble(), e.value.resolved.toDouble()))
                                        .toList(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _KpiCard(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 4)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.blueGrey)),
            const SizedBox(height: 4),
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w900)),
          ],
        ),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _ChartCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}
