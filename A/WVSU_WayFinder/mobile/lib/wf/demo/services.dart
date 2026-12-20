import '../../data/faculty_repository.dart';
import '../services.dart';

WayFinderServices demoServices() =>
    WayFinderServices(faculty: DemoFacultyRepository());
