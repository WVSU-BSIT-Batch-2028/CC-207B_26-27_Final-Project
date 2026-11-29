import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../core/config.dart';
import 'places_repository.dart' show PlacesException;

/// Student-facing faculty profile.
class Faculty {
  const Faculty({required this.recordId, required this.fullName, this.collegeUnit, this.collegeCode,
    this.department, this.positionTitle, this.officialEmail, this.officeHours, this.officePlaceId,
    this.officeName, this.officeFloor, this.officeParentId, this.officeParentName, this.isDemo = false});
  final String recordId;
  final String fullName;
  final String? collegeUnit, collegeCode, department, positionTitle;
  final String? officialEmail, officeHours;
  final String? officePlaceId, officeName, officeParentId, officeParentName;
  final int? officeFloor;
  final bool isDemo;
}

abstract class FacultyRepository {
  bool get isDemo;
  Future<List<Faculty>> search(String query);
  Future<Faculty?> get(String recordId);
}

/// Public faculty reads use named columns and the existing verified-row policy.
class LiveFacultyRepository implements FacultyRepository {
  LiveFacultyRepository(this.config, {http.Client? client}) : _client = client ?? http.Client();
  final AppConfig config;
  final http.Client _client;
  static const _columns = 'id,full_name,position_title,college_id,office_id,official_email,office_hours';
  static const _pageSize = 100;

  @override
  bool get isDemo => false;

  Future<List<Map<String, dynamic>>> _rows(String path) async {
    final http.Response response;
    try {
      response = await _client.get(Uri.parse('${config.restBase}/$path'),
          headers: {'apikey': config.supabasePublishableKey, 'Accept': 'application/json'});
    } catch (_) {
      throw PlacesException('network error');
    }
    if (response.statusCode != 200) throw PlacesException('HTTP ${response.statusCode}');
    return (jsonDecode(response.body) as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, Map<String, dynamic>>> _verifiedPlaces(Iterable<Object?> ids) async {
    final unique = ids.whereType<String>().toSet().toList();
    final byId = <String, Map<String, dynamic>>{};
    for (var offset = 0; offset < unique.length; offset += 50) {
      final filter = unique.skip(offset).take(50).map((id) =>
          Uri.encodeQueryComponent('"${id.replaceAllMapped(RegExp(r'["\\]'), (match) => '\\${match[0]}')}"')).join(',');
      final places = await _rows('places?select=id,kind,name,floor,short_name,parent_id&status=eq.verified&id=in.($filter)');
      for (final place in places) {
        byId[place['id'] as String] = place;
      }
    }
    return byId;
  }

  Future<List<Faculty>> _get(String filter, int pageSize) async {
    final rows = <Map<String, dynamic>>[];
    for (var offset = 0; ; offset += pageSize) {
      final page = await _rows('faculty_directory?select=$_columns&status=eq.verified$filter&order=full_name.asc,id.asc&limit=$pageSize&offset=$offset');
      rows.addAll(page);
      if (pageSize == 1 || page.length < pageSize) break;
    }

    final links = await _verifiedPlaces(rows.expand((row) => [row['office_id'], row['college_id']]));
    final parents = await _verifiedPlaces(links.values
        .where((place) => ['office', 'room'].contains(place['kind']) && !links.containsKey(place['parent_id']))
        .map((place) => place['parent_id']));
    return rows.map((row) {
      final college = links[row['college_id']];
      final linkedOffice = links[row['office_id']];
      final office = ['office', 'room'].contains(linkedOffice?['kind']) ? linkedOffice : null;
      final parentId = office?['parent_id'];
      final linkedParent = links[parentId] ?? parents[parentId];
      final parent = linkedParent?['kind'] == 'building' ? linkedParent : null;
      return Faculty(
        recordId: row['id'] as String,
        fullName: row['full_name'] as String,
        positionTitle: row['position_title'] as String?,
        collegeUnit: college?['name'] as String?,
        collegeCode: college?['short_name'] as String?,
        officialEmail: row['official_email'] as String?,
        officeHours: row['office_hours'] as String?,
        officePlaceId: office?['id'] as String?,
        officeName: office?['name'] as String?,
        officeFloor: office?['floor'] as int?,
        officeParentId: parent?['id'] as String?,
        officeParentName: parent?['name'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<Faculty>> search(String query) {
    final term = Uri.encodeQueryComponent(query.replaceAll(RegExp(r'[*,()\\]'), ' ').trim());
    final filter = term.isEmpty ? '' : '&or=(full_name.ilike.*$term*,position_title.ilike.*$term*,official_email.ilike.*$term*)';
    return _get(filter, _pageSize);
  }

  @override
  Future<Faculty?> get(String recordId) async => (await _get('&id=eq.${Uri.encodeQueryComponent(recordId)}', 1)).firstOrNull;
}

/// DEMO teachers (copy of the web fixture), same publication rule. Only when Supabase is not configured.
class DemoFacultyRepository implements FacultyRepository {
  DemoFacultyRepository({Future<String> Function()? loader}) : _loader = loader ?? (() => rootBundle.loadString('assets/demo/faculty.json'));
  final Future<String> Function() _loader;

  @override
  bool get isDemo => true;

  Future<List<Faculty>> _visible() async => ((jsonDecode(await _loader()) as Map)['faculty'] as List)
      .cast<Map<String, dynamic>>()
      .where((f) => f['isPublished'] == true && f['reviewStatus'] == 'verified')
      .map((f) => Faculty(
            recordId: f['recordId'], fullName: f['fullName'], collegeUnit: f['collegeUnit'], collegeCode: f['collegeCode'],
            department: f['department'], positionTitle: f['positionTitle'], officePlaceId: f['officePlaceId'],
            officialEmail: f['officialEmail'], officeHours: f['officeHours'], isDemo: true,
          ))
      .toList();

  @override
  Future<List<Faculty>> search(String query) async {
    final q = query.trim().toLowerCase();
    return (await _visible()).where((f) => [f.fullName, f.positionTitle, f.officialEmail]
        .whereType<String>().any((value) => value.toLowerCase().contains(q))).toList();
  }

  @override
  Future<Faculty?> get(String recordId) async => (await _visible()).where((f) => f.recordId == recordId).firstOrNull;
}

FacultyRepository createFacultyRepository(AppConfig config) => config.isLive ? LiveFacultyRepository(config) : DemoFacultyRepository();
