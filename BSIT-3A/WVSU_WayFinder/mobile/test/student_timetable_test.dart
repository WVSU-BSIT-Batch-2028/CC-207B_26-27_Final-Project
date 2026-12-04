import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:wvsu_wayfinder/data/schedule.dart';
import 'package:wvsu_wayfinder/wf/live/student_auth.dart';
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
          'user': {
            'id': owner,
            'email': 'student@wvsu.edu.ph',
            'email_confirmed_at': '2026-01-01T00:00:00Z',
            'app_metadata': {'provider': 'google'},
          },
        }),
      );
      final timetable = StudentTimetable(client);
      expect(timetable.userId, owner);
      expect(timetable.email, 'student@wvsu.edu.ph');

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

  test('rejects non-Google and non-wvsu.edu.ph sessions in both StudentAuth and StudentTimetable', () async {
    for (final user in [
      {
        'id': '00000000-0000-0000-0000-000000000010',
        'email': 'outsider@gmail.com',
        'email_confirmed_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'email'},
      },
      {
        'id': '00000000-0000-0000-0000-000000000011',
        'email': 'student@wvsu.edu.ph',
        'email_confirmed_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'email'},
      },
      {
        'id': '00000000-0000-0000-0000-000000000012',
        'email': 'outsider@gmail.com',
        'email_confirmed_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
      },
    ]) {
      final client = SupabaseClient(
        'https://wayfinder.example.test',
        'test-public-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async => http.Response('', 204, request: request)),
      );
      addTearDown(client.dispose);
      await client.auth.setInitialSession(
        jsonEncode({
          'access_token': 'test-access-token',
          'token_type': 'bearer',
          'user': user,
        }),
      );
      final timetable = StudentTimetable(client);
      expect(timetable.userId, isNull);
      expect(timetable.email, isNull);

      final auth = StudentAuth(client);
      addTearDown(auth.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(auth.email, isNull);
      expect(auth.error, 'Sign in with your @wvsu.edu.ph Google account.');
    }
  });

  test('editClass updates meeting time/day and deleteMeetings removes selected rows for owner', () async {
    const owner = '00000000-0000-0000-0000-000000000001';
    const meetingId = '00000000-0000-0000-0000-000000000002';
    final requests = <(String, String, String, Object?)>[];
    final client = SupabaseClient(
      'https://wayfinder.example.test',
      'test-public-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        final body = request.body.isEmpty ? null : jsonDecode(request.body);
        requests.add((request.method, request.url.path, request.url.query, body));
        if (request.url.path == '/rest/v1/class_sessions') {
          return http.Response(
            jsonEncode([{'id': meetingId}]),
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response('', 204, request: request);
      }),
    );
    addTearDown(client.dispose);
    await client.auth.setInitialSession(jsonEncode({
      'access_token': 'test-access-token',
      'token_type': 'bearer',
      'user': {
        'id': owner,
        'email': 'student@wvsu.edu.ph',
        'email_confirmed_at': '2026-01-01T00:00:00Z',
        'app_metadata': {'provider': 'google'},
      },
    }));
    final timetable = StudentTimetable(client);

    await timetable.editClass(
      owner,
      [meetingId],
      meetingId,
      'Network Design',
      'ICT 302',
      weekday: 3,
      startTime: '09:30',
      endTime: '11:00',
    );
    await timetable.deleteMeetings(owner, [meetingId]);

    expect(requests[0].$1, 'POST');
    expect(requests[0].$2, '/rest/v1/rpc/edit_timetable_class');
    expect(requests[1].$1, 'PATCH');
    expect(requests[1].$2, '/rest/v1/class_sessions');
    expect(requests[1].$3, contains('user_id=eq.$owner'));
    expect(requests[1].$3, contains('id=eq.$meetingId'));
    expect((requests[1].$4 as Map)['weekday'], 3);
    expect((requests[1].$4 as Map)['start_time'], '09:30');
    expect((requests[1].$4 as Map)['end_time'], '11:00');
    expect(requests[2].$1, 'DELETE');
    expect(requests[2].$2, '/rest/v1/class_sessions');
    expect(requests[2].$3, contains('user_id=eq.$owner'));
    expect(requests[2].$3, contains('id=in.%28%22$meetingId%22%29'));
  });
}
