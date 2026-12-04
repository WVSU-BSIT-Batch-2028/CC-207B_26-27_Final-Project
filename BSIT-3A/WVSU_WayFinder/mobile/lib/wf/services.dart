import '../core/mode.dart';
import '../data/campus.dart' show CampusPaths;
import '../data/faculty_repository.dart';
import '../data/guide_client.dart';
import '../data/models.dart' show PlaceView;
import '../data/processes_repository.dart';
import 'demo/services.dart';
import 'live/services.dart';

class WayFinderServices {
  const WayFinderServices({this.faculty, this.walkingGraph, this.askGuide, this.processes, this.processOffice});

  final FacultyRepository? faculty;
  final Future<CampusPaths> Function()? walkingGraph;
  final AskGuide? askGuide;
  final ProcessesRepository? processes;
  final Future<PlaceView?> Function(String)? processOffice;
}

WayFinderServices servicesFor(AppMode mode) =>
    mode == AppMode.demo ? demoServices() : liveServices();
