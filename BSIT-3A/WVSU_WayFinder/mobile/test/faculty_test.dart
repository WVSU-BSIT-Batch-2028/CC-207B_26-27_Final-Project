import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/data/faculty_repository.dart';
import 'package:wvsu_wayfinder/data/places_repository.dart';

import 'helpers.dart';

const live = AppConfig(supabaseUrl: 'https://example.supabase.co', supabasePublishableKey: 'sb_publishable_test');

void main() {
  group('LiveFacultyRepository (HTTP mocked)', () {
    test('named columns, verified rule, id as identifier, pages past 500 rows', () async {
      final requests = <http.Request>[];
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        if (req.url.path.endsWith('/wayfinder_faculty')) return http.Response('{}', 404);
        requests.add(req);
        final offset = int.parse(req.url.queryParameters['offset']!);
        if (offset == 0) {
          // A full first page forces a second request.
          final page = List.generate(500, (i) => {'id': 'id-$i', 'full_name': 'Prof $i', 'college_id': 'CICT', 'position_title': 'Instructor I', 'office_id': null});
          return http.Response(jsonEncode(page), 200);
        }
        return http.Response(jsonEncode([{'id': 'abc', 'full_name': 'Prof. Real', 'college_id': 'CICT', 'position_title': 'Instructor I', 'office_id': 'office-reg'}]), 200);
      }));
      final rows = await repo.search('real');
      expect(requests.length, 2);
      final url = Uri.decodeFull(requests.first.url.toString());
      expect(url, contains('/rest/v1/faculty_directory?select=id,full_name,college_id,position_title,office_id&status=eq.verified'));
      expect(url, contains('full_name=ilike.*real*'));
      expect(url, isNot(contains('select=*')));
      expect(requests.first.headers['apikey'], 'sb_publishable_test');
      expect(rows.length, 501);
      expect(rows.last.recordId, 'abc');
      expect(rows.last.positionTitle, 'Instructor I');
      expect(rows.last.collegeCode, 'CICT');
      expect(rows.last.officePlaceId, 'office-reg');
    });

    test('legacy faculty directory still resolves a record ID and filters unpublished rows', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        if (req.url.path.endsWith('/wayfinder_faculty')) return http.Response('{}', 404);
        final query = req.url.queryParameters;
        if (query.containsKey('id')) return http.Response('{"code":"42703"}', 400);
        expect(query['record_id'], 'eq.7');
        expect(query['is_published'], 'eq.true');
        expect(query['review_status'], 'eq.verified');
        return http.Response(jsonEncode([
          {'record_id': 7, 'full_name': 'Prof. Real', 'college_unit': 'College of ICT', 'department': 'Computing'},
        ]), 200);
      }));
      final faculty = await repo.get('7');
      expect(faculty?.recordId, '7');
      expect(faculty?.collegeUnit, 'College of ICT');
      expect(faculty?.department, 'Computing');
    });

    test('faculty_directory 404 (live project) → public.faculty with granted columns; office only from a verified place', () async {
      final urls = <String>[];
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        if (req.url.path.endsWith('/wayfinder_faculty')) return http.Response('{}', 404);
        final u = Uri.decodeFull(req.url.toString());
        urls.add(u);
        if (u.contains('/faculty_directory?')) {
          return http.Response('{"code":"PGRST205","message":"Could not find the table \'public.faculty_directory\' in the schema cache"}', 404);
        }
        if (u.contains('/faculty?')) {
          return http.Response(jsonEncode([
            {'id': 'f-office', 'full_name': 'Ana Reyes', 'department': 'IT', 'college_id': 'college-cict', 'office_id': 'office-it'},
            {'id': 'f-college', 'full_name': 'Ben Cruz', 'department': 'Math', 'college_id': 'college-cict', 'office_id': null},
            {'id': 'f-hidden', 'full_name': 'Cora Diaz', 'department': 'Bio', 'college_id': null, 'office_id': 'office-hidden'},
          ]), 200);
        }
        // RLS: the unpublished office-hidden is not returned to students.
        return http.Response(jsonEncode([
          {'id': 'office-it', 'kind': 'office', 'name': 'IT Faculty Office', 'status': 'verified'},
          {'id': 'college-cict', 'kind': 'college', 'name': 'College of ICT', 'status': 'verified'},
        ]), 200);
      }));
      final rows = await repo.search('');
      final facultyUrl = urls.firstWhere((u) => u.contains('/faculty?'));
      expect(facultyUrl, contains('select=id,full_name,department,college_id,office_id,official_email,office_hours,verified_at'));
      expect(facultyUrl, isNot(contains('select=*')));
      expect({for (final f in rows) f.fullName: f.officePlaceId}, {'Ana Reyes': 'office-it', 'Ben Cruz': null, 'Cora Diaz': null},
          reason: 'a college affiliation alone, or an unpublished office, never enables Show office on map');
      expect(rows[1].collegeUnit, 'College of ICT');
    });

    test('HTTP error throws (no demo fallback in live mode)', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((_) async => http.Response('{}', 404)));
      expect(repo.search(''), throwsA(isA<PlacesException>()));
    });

    test('reads the public projection with email, hours and a verified office', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        expect(req.url.path, '/rest/v1/wayfinder_faculty');
        expect(req.url.queryParameters['or'], contains('position_title.ilike.*Instructor*'));
        return http.Response(jsonEncode([{
          'id': 'profile-1', 'full_name': 'Verified Teacher', 'position_title': 'Instructor',
          'official_email': 'teacher@example.test', 'office_hours': 'Monday, 10 AM',
          'office_id': 'office-1', 'office_name': 'Faculty Office', 'office_floor': 2,
          'office_parent_id': 'building-1', 'office_parent_name': 'Campus Building',
        }]), 200);
      }));
      final profile = (await repo.search('Instructor')).single;
      expect(profile.officialEmail, 'teacher@example.test');
      expect(profile.officeHours, 'Monday, 10 AM');
      expect(profile.officeName, 'Faculty Office');
      expect(profile.officeFloor, 2);
      expect(profile.officeParentId, 'building-1');
    });
  });

  test('demo repository applies the same publication rule', () async {
    final repo = DemoFacultyRepository(loader: () async => fixture('faculty.json'));
    final names = (await repo.search('')).map((f) => f.fullName);
    expect(names, contains('Demo Prof. Maria Mapped'));
    expect(names.where((n) => n.contains('Hidden')), isEmpty);
    expect(await repo.get('demo-fd-5'), isNull);
  });
}
