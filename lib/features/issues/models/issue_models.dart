/// Pure Dart models mirroring FastAPI `schemas.py` (no build_runner required).
///
/// Tip for beginners:
/// `factory Model.fromJson(Map<String, dynamic> json)` converts backend JSON
/// into a strongly-typed Dart object so typos are caught at compile time.

const List<String> kIssueCategories = ['Road', 'Water', 'Electricity', 'Sanitation'];
const List<String> kIssueStatuses = [
  'Reported',
  'Acknowledged',
  'In Progress',
  'Resolved',
  'Reopened',
];
const List<String> kFilterIssueStatuses = [
  ...kIssueStatuses,
  'Withdrawn',
];
const List<String> kLocationContexts = ['General', 'Main Road', 'School', 'Hospital'];

class AssignedWorker {
  final int id;
  final String fullName;
  final String role;

  const AssignedWorker({
    required this.id,
    required this.fullName,
    required this.role,
  });

  factory AssignedWorker.fromJson(Map<String, dynamic> json) {
    return AssignedWorker(
      id: (json['id'] as num?)?.toInt() ?? 0,
      fullName: (json['full_name'] as String?) ?? 'Worker',
      role: (json['role'] as String?) ?? 'field_worker',
    );
  }
}

class IssueModel {
  final int id;
  final String title;
  final String description;
  final String category;
  final String status;
  final double latitude;
  final double longitude;
  final String? landmark;
  final int severity;
  final String locationContext;
  final String? reporterContact;
  final String? imageUrl;
  final String? proofImageUrl;
  final String? resolutionNote;
  final double priorityScore;
  final int upvoteCount;
  final bool hasUpvoted;
  final DateTime? slaDueAt;
  final bool isOverdue;
  final bool isEscalated;
  final int? assignedToId;
  final String? assignedToName;
  final int? supervisingAuthorityId;
  final String? supervisingAuthorityName;
  final List<AssignedWorker> assignedWorkers;
  final bool isAnonymous;
  final int? reporterId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const IssueModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    required this.latitude,
    required this.longitude,
    this.landmark,
    required this.severity,
    required this.locationContext,
    this.reporterContact,
    this.imageUrl,
    this.proofImageUrl,
    this.resolutionNote,
    required this.priorityScore,
    required this.upvoteCount,
    required this.hasUpvoted,
    this.slaDueAt,
    required this.isOverdue,
    required this.isEscalated,
    this.assignedToId,
    this.assignedToName,
    this.supervisingAuthorityId,
    this.supervisingAuthorityName,
    required this.assignedWorkers,
    required this.isAnonymous,
    this.reporterId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory IssueModel.fromJson(Map<String, dynamic> json) {
    final workersRaw = (json['assigned_workers'] as List?) ?? const [];
    return IssueModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? 'Untitled issue',
      description: (json['description'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'Road',
      status: (json['status'] as String?) ?? 'Reported',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      landmark: json['landmark'] as String?,
      severity: (json['severity'] as num?)?.toInt() ?? 3,
      locationContext: (json['location_context'] as String?) ?? 'General',
      reporterContact: json['reporter_contact'] as String?,
      imageUrl: json['image_url'] as String?,
      proofImageUrl: json['proof_image_url'] as String?,
      resolutionNote: json['resolution_note'] as String?,
      priorityScore: (json['priority_score'] as num?)?.toDouble() ?? 0.0,
      upvoteCount: (json['upvote_count'] as num?)?.toInt() ?? 0,
      hasUpvoted: (json['has_upvoted'] as bool?) ?? false,
      slaDueAt: json['sla_due_at'] != null
          ? DateTime.tryParse(json['sla_due_at'].toString())
          : null,
      isOverdue: (json['is_overdue'] as bool?) ?? false,
      isEscalated: (json['is_escalated'] as bool?) ?? false,
      assignedToId: (json['assigned_to_id'] as num?)?.toInt(),
      assignedToName: json['assigned_to_name'] as String?,
      supervisingAuthorityId: (json['supervising_authority_id'] as num?)?.toInt(),
      supervisingAuthorityName: json['supervising_authority_name'] as String?,
      assignedWorkers: workersRaw
          .whereType<Map<String, dynamic>>()
          .map(AssignedWorker.fromJson)
          .toList(),
      isAnonymous: (json['is_anonymous'] as bool?) ?? false,
      reporterId: (json['reporter_id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class AiAnalyzeResult {
  final String category;
  final int severity;
  final String suggestedTitle;
  final String reasoning;
  final String aiProvider;

  const AiAnalyzeResult({
    required this.category,
    required this.severity,
    required this.suggestedTitle,
    required this.reasoning,
    required this.aiProvider,
  });

  factory AiAnalyzeResult.fromJson(Map<String, dynamic> json) {
    return AiAnalyzeResult(
      category: (json['category'] as String?) ?? 'Road',
      severity: ((json['severity'] as num?)?.toInt() ?? 3).clamp(1, 5),
      suggestedTitle: (json['suggested_title'] as String?) ?? '',
      reasoning: (json['reasoning'] as String?) ?? '',
      aiProvider: (json['ai_provider'] as String?) ?? 'heuristic',
    );
  }
}

class DuplicateCandidate {
  final IssueModel issue;
  final double distanceMeters;
  final double similarityScore;

  const DuplicateCandidate({
    required this.issue,
    required this.distanceMeters,
    required this.similarityScore,
  });

  factory DuplicateCandidate.fromJson(Map<String, dynamic> json) {
    return DuplicateCandidate(
      issue: IssueModel.fromJson((json['issue'] as Map<String, dynamic>?) ?? {}),
      distanceMeters: (json['distance_meters'] as num?)?.toDouble() ?? 0.0,
      similarityScore: (json['similarity_score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class TimelineEventModel {
  final int id;
  final int issueId;
  final String actorName;
  final String? oldStatus;
  final String newStatus;
  final String? note;
  final String? proofImageUrl;
  final DateTime createdAt;

  const TimelineEventModel({
    required this.id,
    required this.issueId,
    required this.actorName,
    this.oldStatus,
    required this.newStatus,
    this.note,
    this.proofImageUrl,
    required this.createdAt,
  });

  factory TimelineEventModel.fromJson(Map<String, dynamic> json) {
    return TimelineEventModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      issueId: (json['issue_id'] as num?)?.toInt() ?? 0,
      actorName: (json['actor_name'] as String?) ?? 'System',
      oldStatus: json['old_status'] as String?,
      newStatus: (json['new_status'] as String?) ?? '',
      note: json['note'] as String?,
      proofImageUrl: json['proof_image_url'] as String?,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class CommentModel {
  final int id;
  final int issueId;
  final int authorId;
  final String authorName;
  final bool authorIsAuthority;
  final String content;
  final DateTime createdAt;

  const CommentModel({
    required this.id,
    required this.issueId,
    required this.authorId,
    required this.authorName,
    required this.authorIsAuthority,
    required this.content,
    required this.createdAt,
  });

  factory CommentModel.fromJson(Map<String, dynamic> json) {
    return CommentModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      issueId: (json['issue_id'] as num?)?.toInt() ?? 0,
      authorId: (json['author_id'] as num?)?.toInt() ?? 0,
      authorName: (json['author_name'] as String?) ?? 'Citizen',
      authorIsAuthority: (json['author_is_authority'] as bool?) ?? false,
      content: (json['content'] as String?) ?? '',
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Persisted offline report draft stored in SQLite (`offline_drafts` table).
class OfflineDraft {
  final int? id;
  final String title;
  final String description;
  final String category;
  final int severity;
  final String locationContext;
  final String? landmark;
  final String? reporterContact;
  final double latitude;
  final double longitude;
  final String? localImagePath;
  final String status;
  final String? lastError;
  final String createdAt;

  const OfflineDraft({
    this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.severity,
    required this.locationContext,
    this.landmark,
    this.reporterContact,
    required this.latitude,
    required this.longitude,
    this.localImagePath,
    this.status = 'pending',
    this.lastError,
    required this.createdAt,
  });

  Map<String, dynamic> toDbMap() => {
        if (id != null) 'id': id,
        'title': title,
        'description': description,
        'category': category,
        'severity': severity,
        'location_context': locationContext,
        'landmark': landmark,
        'reporter_contact': reporterContact,
        'latitude': latitude,
        'longitude': longitude,
        'local_image_path': localImagePath,
        'status': status,
        'last_error': lastError,
        'created_at': createdAt,
      };

  factory OfflineDraft.fromDbMap(Map<String, dynamic> map) => OfflineDraft(
        id: (map['id'] as num?)?.toInt(),
        title: (map['title'] as String?) ?? '',
        description: (map['description'] as String?) ?? '',
        category: (map['category'] as String?) ?? 'Road',
        severity: (map['severity'] as num?)?.toInt() ?? 3,
        locationContext: (map['location_context'] as String?) ?? 'General',
        landmark: map['landmark'] as String?,
        reporterContact: map['reporter_contact'] as String?,
        latitude: (map['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (map['longitude'] as num?)?.toDouble() ?? 0.0,
        localImagePath: map['local_image_path'] as String?,
        status: (map['status'] as String?) ?? 'pending',
        lastError: map['last_error'] as String?,
        createdAt: (map['created_at'] as String?) ?? DateTime.now().toIso8601String(),
      );
}
