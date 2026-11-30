import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/schedule.dart';
import '../../data/schedule_documents.dart';

class StudentTimetable {
  StudentTimetable(this._client);
  final SupabaseClient _client;

  String? get userId => _client.auth.currentSession?.user.id;
  String? get email => _client.auth.currentSession?.user.email;
  Stream<String?> get accountChanges =>
      _client.auth.onAuthStateChange.map((event) => event.session?.user.id);

  Future<void> signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
  }

  Future<bool> createAccount(String email, String password) async {
    final result = await _client.auth.signUp(email: email, password: password);
    return result.session != null;
  }

  Future<void> signOut() => _client.auth.signOut(scope: SignOutScope.local);

  Future<List<ClassSession>> load(String owner) async {
    _requireAccount(owner);
    const pageSize = 500;
    final timetable = <ClassSession>[];
    for (var offset = 0; ; offset += pageSize) {
      final rows = await _client
          .from('class_sessions')
          .select()
          .eq('user_id', owner)
          .order('weekday')
          .order('start_time')
          .order('id')
          .range(offset, offset + pageSize - 1);
      _requireAccount(owner);
      timetable.addAll(rows.map(ClassSession.fromJson));
      if (rows.length < pageSize) return timetable;
    }
  }

  Future<int> save(
    String owner,
    List<ClassSession> meetings, {
    ScheduleDocument? document,
    bool replace = false,
  }) async {
    _requireAccount(owner);
    String? path;
    if (document != null) {
      final extension = document.storagePath.split('.').last.toLowerCase();
      final mimeType = switch (extension) {
        'pdf' => 'application/pdf',
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        'webp' => 'image/webp',
        _ => throw const FormatException(
          'Choose a PDF, JPG, PNG or WebP file.',
        ),
      };
      final bytes = await document.readBytes();
      _requireAccount(owner);
      path = '$owner/${document.id}.$extension';
      await _client.storage
          .from('schedule-images')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: true),
          );
    }
    _requireAccount(owner);
    return await _client.rpc<int>(
      replace ? 'replace_student_timetable' : 'import_student_timetable',
      params: {
        'expected_user': owner,
        'import_upload': document?.id,
        'original_path': path,
        'meetings': meetings.map((meeting) => meeting.toJson()).toList(),
      },
    );
  }

  Future<void> editClass(
    String owner, List<String> meetingIds, String roomMeeting,
    String subject, String classroom,
  ) async {
    _requireAccount(owner);
    await _client.rpc<void>('edit_timetable_class', params: {
      'expected_user': owner,
      'meeting_ids': meetingIds,
      'target_meeting': roomMeeting,
      'new_subject': subject,
      'new_room': classroom,
    });
  }

  Future<void> setProfessor(
    String owner,
    List<String> meetingIds,
    String? professor,
  ) async {
    _requireAccount(owner);
    await _client.rpc<void>(
      'set_timetable_professor',
      params: {
        'expected_user': owner,
        'meeting_ids': meetingIds,
        'professor': professor,
      },
    );
  }

  void _requireAccount(String owner) {
    if (userId != owner) throw StateError('The signed-in account changed.');
  }
}
