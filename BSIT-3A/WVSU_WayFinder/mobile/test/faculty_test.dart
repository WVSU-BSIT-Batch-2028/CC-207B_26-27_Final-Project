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

    test('HTTP error throws (no demo fallback in live mode)', () async {
      final repo = LiveFacultyRepository(live, client: MockClient((_) async => http.Response('{}', 404)));
      expect(repo.search(''), throwsA(isA<PlacesException>()));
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
