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
    test('uses named public columns, the verified filter and stable pagination', () async {
      final offsets = <int>[];
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        expect(req.url.path, '/rest/v1/faculty_directory');
        final query = req.url.queryParameters;
        expect(query['status'], 'eq.verified');
        expect(query['order'], 'full_name.asc,id.asc');
        expect(query['select'], 'id,full_name,position_title,college_id,office_id,official_email,office_hours');
        expect(query['or'], contains('position_title.ilike.*Instructor*'));
        expect(req.headers['apikey'], 'sb_publishable_test');
        final offset = int.parse(query['offset']!);
        offsets.add(offset);
        final page = List.generate(offset == 0 ? 100 : 1, (i) => {
          'id': '00000000-0000-0000-0000-${(offset + i).toString().padLeft(12, '0')}',
          'full_name': 'Instructor $i', 'position_title': 'Instructor',
        });
        return http.Response(jsonEncode(page), 200);
      }));
      expect(await repo.search('Instructor'), hasLength(101));
      expect(offsets, [0, 100]);
    });

    test('reads a UUID profile and links only verified places', () async {
      const id = '00000000-0000-0000-0000-000000000042';
      final repo = LiveFacultyRepository(live, client: MockClient((req) async {
        final query = req.url.queryParameters;
        expect(query['status'], 'eq.verified');
        if (req.url.path.endsWith('/faculty_directory')) {
          expect(query['id'], 'eq.$id');
          return http.Response(jsonEncode([{
            'id': id, 'full_name': 'Verified Teacher', 'position_title': 'Instructor',
            'official_email': 'teacher@example.test', 'office_hours': 'Monday, 10 AM',
            'college_id': 'college-cict', 'office_id': 'office-it',
          }]), 200);
        }
        expect(req.url.path, '/rest/v1/places');
        final places = query['id']!.contains('building-it') ? [
          {'id': 'building-it', 'kind': 'building', 'name': 'IT Building'},
        ] : [
          {'id': 'college-cict', 'kind': 'college', 'name': 'College of ICT', 'short_name': 'CICT'},
          {'id': 'office-it', 'kind': 'office', 'name': 'Faculty Office', 'floor': 2, 'parent_id': 'building-it'},
        ];
        return http.Response(jsonEncode(places), 200);
      }));
      final profile = (await repo.get(id))!;
      expect(profile.recordId, id);
      expect(profile.officialEmail, 'teacher@example.test');
      expect(profile.officeHours, 'Monday, 10 AM');
      expect(profile.collegeCode, 'CICT');
      expect(profile.officeName, 'Faculty Office');
      expect(profile.officeFloor, 2);
      expect(profile.officeParentId, 'building-it');
    });

    test('a missing office does not inherit the college location', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((req) async => http.Response(jsonEncode(
        req.url.path.endsWith('/faculty_directory') ? [
          {'id': '00000000-0000-0000-0000-000000000042', 'full_name': 'Verified Teacher',
            'college_id': 'college-cict', 'office_id': 'hidden-office'},
        ] : [
          {'id': 'college-cict', 'kind': 'college', 'name': 'College of ICT'},
        ],
      ), 200)));
      final profile = (await repo.get('00000000-0000-0000-0000-000000000042'))!;
      expect(profile.collegeUnit, 'College of ICT');
      expect(profile.officePlaceId, isNull);
    });

    test('a live error does not substitute demo records', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((_) async => http.Response('{}', 403)));
      await expectLater(repo.search(''), throwsA(isA<PlacesException>()));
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
