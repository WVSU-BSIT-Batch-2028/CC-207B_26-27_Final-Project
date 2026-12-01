import '../data/processes_repository.dart';
import 'core.dart';

/// Public links verified against WVSU's downloads page on 2026-12-01.
/// These are supplementary resources, not additional process requirements.
class ProcessResource {
  const ProcessResource(this.title, this.url, {this.form = true});
  final String title, url;
  final bool form;
}
const officialDownloads = ProcessResource('Browse official WVSU downloads', 'https://wvsu.edu.ph/resources/downloadable/', form: false);
List<ProcessResource> processResources(ProcessGuide guide) {
  const base = 'https://wvsu.edu.ph/files/pdf/downloads/';
  final result = <ProcessResource>[];
  if (guide.id == 'leave_of_absence') result.add(const ProcessResource('Leave of Absence · REG-SOI-02-F07', '${base}registrar/WVSU-REG-SOI-02-F07.pdf'));
  if ((guide.id == 'within_campus_activity_permit' || guide.id == 'activity')) result.add(const ProcessResource('Within-campus Permit B · OSA-SOI-02-F01', '${base}osa/WVSU-OSA-SOI-02-F01.pdf'));
  if ((guide.id == 'off_campus_activity_permit' || guide.id == 'activity')) result.add(const ProcessResource('Off-campus Permit B · OSA-SOI-02-F03', '${base}osa/WVSU-OSA-SOI-02-F03.pdf'));
  if (guide.id.contains('campus_activity_permit') || guide.id == 'activity') {
    result.add(const ProcessResource('Parent / guardian consent · OSA-SOI-02-F02', '${base}osa/WVSU-OSA-SOI-02-F02.pdf'));
    if (guide.id == 'within_campus_activity_permit') result.add(const ProcessResource('Permit to use physical facilities', '${base}admin/WVSU-ADM-SOI-01-F01.pdf'));
  }
  if (guide.id == 'student_organization_accreditation') result.add(const ProcessResource('Organization accreditation · Forms F01–F08', '${base}osa/WVSU-OSA-SOI-03-F01.pdf'));
  if (guide.source?.toLowerCase().contains('student handbook') == true) result.add(const ProcessResource('Student Handbook · 2022 edition', '${base}osa/2022-student-handbook.pdf', form: false));
  // Respect links supplied in live guide text as well as the verified resource catalog.
  for (final text in [guide.source, ...guide.documents, ...guide.notes].whereType<String>()) {
    for (final match in RegExp(r'https://[^\s<>"\)]+').allMatches(text)) {
      final url = match.group(0)!.replaceFirst(RegExp(r'[.,;]+$'), '');
      final uri = Uri.tryParse(url);
      if (uri != null && (uri.host == 'wvsu.edu.ph' || uri.host.endsWith('.wvsu.edu.ph')) && !result.any((r) => r.url == url)) result.add(ProcessResource('Official document reference', url, form: false));
    }
  }
  return [...result, officialDownloads];
}

class ProcessDestination {
  const ProcessDestination({required this.id, required this.name, required this.building, required this.buildingName, required this.floor, this.shape});
  final String id, name, building, buildingName;
  final int? floor;
  final String? shape;
  String get route => '/map/place/$building?room=${enc(id)}&from=process';
}

/// Resolve only exact catalog records. Text matches are labelled as referenced offices.
List<ProcessDestination> processDestinations(WFData data, ProcessStep step) {
  final ids = <String>{};
  if (step.officePlaceId != null) { ids.add(step.officePlaceId!); }
  else {
    final text = '${step.title} ${step.action}'.toLowerCase();
    if (RegExp(r'\bregistrar\b|admission and records').hasMatch(text)) ids.add('office-administration-f1-registrar');
    if (RegExp(r'student affairs|\bosa\b').hasMatch(text)) ids.add('office-hometel-f2-office-of-the-student-affairs');
    if (text.contains('admission office')) ids.add('office-administration-f1-admission-office');
  }
  final result = <ProcessDestination>[];
  for (final id in ids) {
    final room = (data.catalog.data['rooms'] as List).where((r) => r['id'] == id).firstOrNull;
    if (room == null) continue;
    final building = (data.catalog.data['buildings'] as List).where((b) => b['id'] == room['building_id']).firstOrNull;
    if (building == null) continue;
    final app = building['app'] as String;
    result.add(ProcessDestination(id: id, name: room['name'] as String, building: app, buildingName: data.places[app]['name'] as String,
      floor: room['floor'] as int?, shape: data.places[app]['shape'] as String?));
  }
  return result;
}
