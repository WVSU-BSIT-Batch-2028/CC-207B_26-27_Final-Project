import '../core/mode.dart';
import '../data/campus.dart' show CampusPaths;
import '../data/faculty_repository.dart';
import '../data/guide_client.dart';
import 'demo/services.dart';
import 'live/services.dart';

class WayFinderServices {
  const WayFinderServices({this.faculty, this.walkingGraph, this.askGuide});

  final FacultyRepository? faculty;
  final Future<CampusPaths> Function()? walkingGraph;
  final AskGuide? askGuide;
}

WayFinderServices servicesFor(AppMode mode) =>
    mode == AppMode.demo ? demoServices() : liveServices();
