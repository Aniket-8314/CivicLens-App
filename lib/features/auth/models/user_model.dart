/// Dart mirror of FastAPI `schemas.UserResponse`.
///
/// Supports all 4 CivicLens roles shared with the React web app:
/// - `citizen`
/// - `field_worker`
/// - `authority`
/// - `admin`
class UserModel {
  final int id;
  final String email;
  final String fullName;
  final bool isAuthority;
  final String role;
  final String? telegramChatId;
  final DateTime? createdAt;

  const UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.isAuthority,
    required this.role,
    this.telegramChatId,
    this.createdAt,
  });

  bool get isAdmin => role == 'admin';
  bool get isFieldWorker => role == 'field_worker';
  bool get isAuthorityOrAdmin => isAuthority || role == 'authority' || isAdmin;
  bool get isStaff => isAuthorityOrAdmin || isFieldWorker;

  String get roleLabel {
    switch (role) {
      case 'admin':
        return 'Admin';
      case 'authority':
        return 'Authority';
      case 'field_worker':
        return 'Field Worker';
      default:
        return 'Citizen';
    }
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      email: (json['email'] as String?) ?? '',
      fullName: (json['full_name'] as String?) ?? 'Citizen',
      isAuthority: (json['is_authority'] as bool?) ?? false,
      role: (json['role'] as String?) ?? 'citizen',
      telegramChatId: json['telegram_chat_id'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'full_name': fullName,
        'is_authority': isAuthority,
        'role': role,
        'telegram_chat_id': telegramChatId,
        'created_at': createdAt?.toIso8601String(),
      };
}
