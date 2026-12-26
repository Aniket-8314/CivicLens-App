/// Formats SLA countdown badges matching backend targets:
/// Electricity: 24h | Water: 48h | Sanitation: 48h | Road: 72h.
class SlaUtils {
  SlaUtils._();

  static String formatRemaining(DateTime? slaDueAt, {required String status}) {
    if (slaDueAt == null) return 'No SLA';
    if (status == 'Resolved') return 'Completed';

    final diff = slaDueAt.toLocal().difference(DateTime.now());
    if (diff.isNegative) {
      final abs = diff.abs();
      if (abs.inDays > 0) return 'Overdue by ${abs.inDays}d ${abs.inHours % 24}h';
      if (abs.inHours > 0) return 'Overdue by ${abs.inHours}h ${abs.inMinutes % 60}m';
      return 'Overdue by ${abs.inMinutes}m';
    }

    if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h left';
    if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m left';
    return '${diff.inMinutes}m left';
  }

  static String timeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime.toLocal());
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
  }
}
