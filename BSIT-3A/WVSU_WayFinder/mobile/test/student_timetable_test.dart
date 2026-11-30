import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/live/student_timetable.dart';

void main() {
  test(
    'uses deployed timetable RPC arguments and keeps professor edits separate',
    () async {
      const owner = '00000000-0000-0000-0000-000000000001';
      const meeting = ClassSession(
        id: '00000000-0000-0000-0000-000000000002',
        subject: 'Networks',
        weekday: 1,
        start: '08:00',
        end: '09:00',
        roomCodeRaw: 'ICT 301',
        professor: 'Prof Cruz',
      );
      final calls = <List<Object?>>[];
      final client = SupabaseClient(
        'https://wayfinder.example.test',
        'test-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          expect(request.method, 'POST');
          calls.add([request.url.path, jsonDecode(request.body)]);
          return request.url.path.endsWith('/replace_student_timetable')
              ? http.Response(
                  '1',
                  200,
                  headers: {'content-type': 'application/json'},
                  request: request,
                )
              : http.Response('', 204, request: request);
        }),
      );
      addTearDown(client.dispose);
      await client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'test-access-token',
          'token_type': 'bearer',
          'user': {'id': owner},
        }),
      );
      final timetable = StudentTimetable(client);

      await timetable.editClass(
        owner,
        [meeting.id],
        meeting.id,
        'Network Design',
        'ICT 302',
      );
      await timetable.setProfessor(owner, [meeting.id], null);
      expect(await timetable.save(owner, [meeting], replace: true), 1);
      await expectLater(
        timetable.editClass(
          'other-account',
          [meeting.id],
          meeting.id,
          'Wrong',
          '',
        ),
        throwsStateError,
      );
      expect(calls, [
        [
          '/rest/v1/rpc/edit_timetable_class',
          {
            'expected_user': owner,
            'meeting_ids': [meeting.id],
            'target_meeting': meeting.id,
            'new_subject': 'Network Design',
            'new_room': 'ICT 302',
          },
        ],
        [
          '/rest/v1/rpc/set_timetable_professor',
          {
            'expected_user': owner,
            'meeting_ids': [meeting.id],
            'professor': null,
          },
        ],
        [
          '/rest/v1/rpc/replace_student_timetable',
          {
            'expected_user': owner,
            'import_upload': null,
            'original_path': null,
            'meetings': [meeting.toJson()],
          },
        ],
      ]);
    },
  );
}
