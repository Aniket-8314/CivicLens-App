import 'package:civiclens_app/core/network/api_client.dart';
import 'package:civiclens_app/core/storage/camera_recovery.dart';
import 'package:civiclens_app/core/storage/updates_tracker.dart';
import 'package:civiclens_app/core/utils/location_utils.dart';
import 'package:civiclens_app/core/utils/place_search.dart';
import 'package:civiclens_app/core/utils/sla_utils.dart';
import 'package:civiclens_app/core/utils/update_checker.dart';
import 'package:civiclens_app/features/auth/models/user_model.dart';
import 'package:civiclens_app/features/issues/models/issue_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

    test('accepts only strict https release download URLs', () {
      expect(
        UpdateChecker.isSafeHttpsUrl('https://github.com/Aniket-8314/CivicLens-App/releases/download/v1.3.0/app.apk'),
        true,
      );
      expect(UpdateChecker.isSafeHttpsUrl('http://github.com/app.apk'), false);
      expect(UpdateChecker.isSafeHttpsUrl('javascript:alert(1)'), false);
      expect(UpdateChecker.isSafeHttpsUrl(''), false);
    });
  });

  group('PlaceSuggestion', () {
    test('parses Nominatim place result safely', () {
      final place = PlaceSuggestion.fromNominatimJson({
        'name': 'Gandhi Maidan',
        'display_name': 'Gandhi Maidan, Patna, Bihar, India',
        'lat': '25.6184',
        'lon': '85.1445',
      });
      expect(place.shortName, 'Gandhi Maidan');
      expect(place.latitude, closeTo(25.6184, 0.0001));
      expect(place.longitude, closeTo(85.1445, 0.0001));
    });
  });

  group('LocationUtils & error safety', () {
    test('distanceMeters and formatDistance format nicely', () {
      final d = LocationUtils.distanceMeters(25.5358, 84.8511, 25.5380, 84.8528);
      expect(d, greaterThan(200));
      expect(d, lessThan(400));
      expect(LocationUtils.formatDistance(350), '350 m away');
      expect(LocationUtils.formatDistance(2400), '2.4 km away');
    });

    test('parseApiError masks HTTP 500 SQL leaks and handles 429', () {
      final req = RequestOptions(path: '/test');
      final err500 = DioException(
        requestOptions: req,
        response: Response(
          requestOptions: req,
          statusCode: 500,
          data: {'detail': 'SELECT signing_secret FROM workspaces OperationalError'},
        ),
      );
      expect(parseApiError(err500), isNot(contains('signing_secret')));

      final err429 = DioException(
        requestOptions: req,
        response: Response(
          requestOptions: req,
          statusCode: 429,
          headers: Headers.fromMap({
            'retry-after': ['30'],
          }),
        ),
      );
      expect(parseApiError(err429), contains('30s'));
    });
  });

  group('UpdatesTrackerService', () {
    test('does not spam on first snapshot, detects status changes, and clears unread', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final initial = [
        IssueModel.fromJson({
          'id': 10,
          'title': 'Pothole on Main Rd',
          'category': 'Roads',
          'status': 'Reported',
          'latitude': 25.5358,
          'longitude': 84.8511,
        }),
      ];

      final unread1 = await UpdatesTrackerService.detectChanges(prefs, initial);
      expect(unread1, 0);
      expect(UpdatesTrackerService.getEvents(prefs), isEmpty);

      final updated = [
        IssueModel.fromJson({
          'id': 10,
          'title': 'Pothole on Main Rd',
          'category': 'Roads',
          'status': 'In Progress',
          'latitude': 25.5358,
          'longitude': 84.8511,
        }),
      ];

      final unread2 = await UpdatesTrackerService.detectChanges(prefs, updated);
      expect(unread2, 1);
      final events = UpdatesTrackerService.getEvents(prefs);
      expect(events.length, 1);
      expect(events.first.issueId, 10);
      expect(events.first.oldStatus, 'Reported');
      expect(events.first.newStatus, 'In Progress');

      await UpdatesTrackerService.markAllRead(prefs);
      expect(UpdatesTrackerService.getUnreadCount(prefs), 0);
      expect(UpdatesTrackerService.getEvents(prefs).length, 1);
    });
  });

  group('CameraRecovery', () {
    test('persists and clears pending report form state across restarts', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await CameraRecovery.savePendingReport(
        prefs,
        title: 'Broken Drain',
        description: 'Near school gate',
        category: 'Drainage',
        severity: 4,
        locationContext: 'School',
        landmark: 'Main Gate',
        contact: '9876543210',
        lat: 25.5358,
        lng: 84.8511,
      );

      final pending = CameraRecovery.readPending(prefs);
      expect(pending, isNotNull);
      expect(pending!['target'], 'report');
      expect(pending['title'], 'Broken Drain');
      expect(pending['severity'], 4);
      expect(pending['lat'], closeTo(25.5358, 0.0001));

      await CameraRecovery.clearPending(prefs);
      expect(CameraRecovery.readPending(prefs), isNull);
    });
  });
}
