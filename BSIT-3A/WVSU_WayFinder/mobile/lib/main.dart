import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config.dart';
import 'wf/app.dart';
import 'wf/live/student_timetable.dart';

/// WVSU WayFinder. The redesigned app (lib/wf/) follows the WayFinder-SVGs design.
/// The previous app (lib/app.dart, WayFinderApp) is kept for its tests and live-data code.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  StudentTimetable? timetable;
  if (config.isLive) {
    final supabase = await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabasePublishableKey,
    );
    timetable = StudentTimetable(supabase.client);
  }
  runApp(await WFApp.boot(timetable: timetable));
}
