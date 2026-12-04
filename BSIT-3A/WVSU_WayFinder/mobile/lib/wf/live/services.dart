import '../../core/config.dart';
import '../../data/campus.dart';
import '../../data/faculty_repository.dart';
import '../../data/guide_client.dart';
import '../../data/places_repository.dart';
import '../../data/processes_repository.dart';
import '../services.dart';

WayFinderServices liveServices() {
  final config = AppConfig.fromEnvironment();
  if (!config.isLive) return const WayFinderServices();
  return WayFinderServices(
    faculty: LiveFacultyRepository(config),
    walkingGraph: LiveCampusRepository(config).loadGraph,
    askGuide: GuideClient(config, requireEvidence: true).ask,
    processes: LiveProcessesRepository(config),
    processOffice: LivePlacesRepository(config).getProcessOffice,
  );
}
