import '../../core/config.dart';
import '../../data/campus.dart';
import '../../data/faculty_repository.dart';
import '../services.dart';

WayFinderServices liveServices() {
  final config = AppConfig.fromEnvironment();
  if (!config.isLive) return const WayFinderServices();
  return WayFinderServices(
    faculty: LiveFacultyRepository(config),
    walkingGraph: LiveCampusRepository(config).loadGraph,
  );
}
