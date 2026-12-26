import 'package:civiclens_app/core/utils/sla_utils.dart';
import 'package:civiclens_app/core/utils/update_checker.dart';
import 'package:civiclens_app/features/auth/models/user_model.dart';
import 'package:civiclens_app/features/issues/models/issue_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Forward-compatible JSON parsing', () {
    test('IssueModel handles missing or newly added backend fields safely', () {
      final issue = IssueModel.fromJson({
        'id': 42,
        'title': 'Broken streetlight',
        'future_ward_polygon_id': 'WARD-99',
        'category': 'Electricity',
        'status': 'Reported',
        'latitude': 25.5358,
        'longitude': 84.8511,
      });

      expect(issue.id, 42);
      expect(issue.category, 'Electricity');
      expect(issue.severity, 3);
      expect(issue.assignedWorkers, isEmpty);
      expect(issue.hasUpvoted, false);
    });
  });

  group('All 4 CivicLens roles', () {
    test('citizen permissions', () {
      final u = UserModel.fromJson({
        'id': 1,
        'email': 'c@test.com',
        'full_name': 'Citizen',
        'is_authority': false,
        'role': 'citizen',
      });
      expect(u.roleLabel, 'Citizen');
      expect(u.isStaff, false);
      expect(u.isAuthorityOrAdmin, false);
    });

    test('field_worker permissions', () {
      final u = UserModel.fromJson({
        'id': 2,
        'email': 'w@test.com',
        'full_name': 'Worker',
        'is_authority': false,
        'role': 'field_worker',
      });
      expect(u.roleLabel, 'Field Worker');
      expect(u.isFieldWorker, true);
      expect(u.isStaff, true);
      expect(u.isAuthorityOrAdmin, false);
    });

    test('authority permissions', () {
      final u = UserModel.fromJson({
        'id': 3,
        'email': 'a@test.com',
        'full_name': 'Officer',
        'is_authority': true,
        'role': 'authority',
      });
      expect(u.roleLabel, 'Authority');
      expect(u.isAuthorityOrAdmin, true);
      expect(u.isStaff, true);
      expect(u.isAdmin, false);
    });

    test('admin permissions', () {
      final u = UserModel.fromJson({
        'id': 4,
        'email': 'adm@test.com',
        'full_name': 'Admin',
        'is_authority': true,
        'role': 'admin',
      });
      expect(u.roleLabel, 'Admin');
      expect(u.isAdmin, true);
      expect(u.isAuthorityOrAdmin, true);
      expect(u.isStaff, true);
    });
  });

  group('SlaUtils', () {
    test('formats resolved and null SLA correctly', () {
      expect(SlaUtils.formatRemaining(null, status: 'Reported'), 'No SLA');
      expect(
        SlaUtils.formatRemaining(
          DateTime.now().subtract(const Duration(hours: 2)),
          status: 'Resolved',
        ),
        'Completed',
      );
    });

    test('formats overdue SLA message', () {
      final past = DateTime.now().subtract(const Duration(hours: 3, minutes: 10));
      expect(SlaUtils.formatRemaining(past, status: 'In Progress'), contains('Overdue'));
    });
  });

  group('UpdateChecker', () {
    test('detects newer semantic versions correctly', () {
      expect(UpdateChecker.isNewerVersion('1.2.1', 'v1.3.0'), true);
      expect(UpdateChecker.isNewerVersion('1.2.1', '1.2.2'), true);
      expect(UpdateChecker.isNewerVersion('1.2.1', 'v1.2.1'), false);
      expect(UpdateChecker.isNewerVersion('1.3.0', 'v1.2.9'), false);
    });
  });
}
