import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/location_utils.dart';
import '../../../../core/utils/sla_utils.dart';
import '../../models/issue_models.dart';
import 'civic_image.dart';

/// Reusable card showing one civic issue in the Community Feed & My Jobs list.
///
/// Flutter tip for beginners:
/// `StatelessWidget` is just like a pure React function component without
/// local state — it takes inputs (`issue`, `onTap`, `onUpvote`) and returns UI.
class IssueCard extends StatelessWidget {
  final IssueModel issue;
  final double? distanceMeters;
  final VoidCallback onTap;
  final VoidCallback onUpvote;
  final VoidCallback? onShowOnMap;

  const IssueCard({
    super.key,
    required this.issue,
    this.distanceMeters,
    required this.onTap,
    required this.onUpvote,
    this.onShowOnMap,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = AppTheme.statusColor(issue.status);
    final categoryColor = AppTheme.categoryColor(issue.category);
    final slaText = SlaUtils.formatRemaining(issue.slaDueAt, status: issue.status);
    final isCritical = issue.severity >= 5 &&
        (issue.locationContext == 'Hospital' || issue.locationContext == 'School');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (issue.imageUrl != null && issue.imageUrl!.isNotEmpty)
              SizedBox(
                height: 150,
                width: double.infinity,
                child: CivicImage(
                  pathOrUrl: issue.imageUrl!,
                  fit: BoxFit.cover,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _Pill(
                        label: issue.category,
                        color: categoryColor,
                        icon: AppTheme.categoryIcon(issue.category),
                      ),
                      const SizedBox(width: 6),
                      _Pill(label: issue.status, color: statusColor),
                      if (isCritical) ...[
                        const SizedBox(width: 6),
                        const _Pill(
                          label: 'CRITICAL',
                          color: AppTheme.dangerRed,
                          icon: Icons.priority_high_rounded,
                        ),
                      ],
                      const Spacer(),
                      if (issue.isOverdue)
                        const Icon(Icons.warning_amber_rounded,
                            size: 18, color: AppTheme.dangerRed),
                      const SizedBox(width: 4),
                      Text(
                        'P${issue.priorityScore.round()}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Colors.blueGrey,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    issue.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    issue.description,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).hintColor,
                        ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if ((issue.landmark != null && issue.landmark!.trim().isNotEmpty) ||
                      distanceMeters != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 15, color: Theme.of(context).hintColor),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              if (issue.landmark != null && issue.landmark!.trim().isNotEmpty)
                                issue.landmark!.trim(),
                              if (distanceMeters != null)
                                LocationUtils.formatDistance(distanceMeters!),
                            ].join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        slaText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: issue.isOverdue
                              ? AppTheme.dangerRed
                              : issue.status == 'Resolved'
                                  ? AppTheme.successGreen
                                  : Colors.blueGrey,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '• ${SlaUtils.timeAgo(issue.createdAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const Spacer(),
                      if (onShowOnMap != null) ...[
                        InkWell(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            onShowOnMap!();
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.grey.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Icon(
                              Icons.map_outlined,
                              size: 15,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onUpvote();
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: issue.hasUpvoted
                                ? AppTheme.accentBlue.withOpacity(0.12)
                                : Colors.grey.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                issue.hasUpvoted
                                    ? Icons.thumb_up_rounded
                                    : Icons.thumb_up_outlined,
                                size: 15,
                                color: issue.hasUpvoted
                                    ? AppTheme.accentBlue
                                    : Theme.of(context).hintColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                '${issue.upvoteCount}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: issue.hasUpvoted
                                      ? AppTheme.accentBlue
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _Pill({required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
