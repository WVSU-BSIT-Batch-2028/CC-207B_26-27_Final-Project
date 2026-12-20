import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/schedule.dart';
import '../../data/schedule_documents.dart';

class StudentTimetable {
  StudentTimetable(this._client);
  final SupabaseClient _client;

  String? get userId => _client.auth.currentSession?.user.id;
  String? get email => _client.auth.currentSession?.user.email;
  Map<String, dynamic> get profileDetails =>
      Map<String, dynamic>.from(_client.auth.currentUser?.userMetadata ?? const {});

  Future<void> saveProfileDetails(Map<String, dynamic> profile) async {
    if (userId == null) throw StateError('Sign in to save your profile.');
    await _client.auth.updateUser(UserAttributes(data: {'wayfinder_profile': profile}));
  }

  Stream<String?> get accountChanges =>
      _client.auth.onAuthStateChange.map((event) => event.session?.user.id);

  Future<bool> signInWithGoogle() => _client.auth.signInWithOAuth(
    OAuthProvider.google,
    redirectTo: kIsWeb ? '${Uri.base.origin}/' : 'io.wvsu.wayfinder://login-callback',
    queryParams: {'prompt': 'select_account'},
  );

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
    try {
      return await _client.rpc<int>(
      replace ? 'replace_student_timetable' : 'import_student_timetable',
      params: {
        'expected_user': owner,
        'import_upload': document?.id,
        'original_path': path,
        'meetings': meetings.map((meeting) => meeting.toJson()).toList(),
      },
    );
    } on PostgrestException catch (error) {
      if (replace && error.code == 'PGRST202') {
        throw const ScheduleSaveFailure(
          'Timetable replacement is not available on the server yet. Your current timetable has not changed. Contact the app administrator to enable replacement.',
        );
      }
      rethrow;
    }
  }

  Future<void> editClass(String owner, List<String> ids, String meetingId, String subject, String room) async {
    _requireAccount(owner);
    await _client.rpc<void>('edit_timetable_class', params: {
      'expected_user': owner, 'meeting_ids': ids, 'target_meeting': meetingId,
      'new_subject': subject, 'new_room': room,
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
