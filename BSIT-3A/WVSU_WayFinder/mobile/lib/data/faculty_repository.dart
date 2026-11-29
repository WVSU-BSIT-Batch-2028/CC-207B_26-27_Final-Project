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

  factory Faculty.fromRow(Map<String, dynamic> r) => Faculty(
        recordId: '${r['id'] ?? r['record_id']}',
        fullName: r['full_name'] as String,
        collegeUnit: (r['college_name'] ?? r['college_unit']) as String?,
        collegeCode: (r['college_code'] ?? r['college_id']) as String?,
        department: r['department'] as String?,
        positionTitle: r['position_title'] as String?,
        officialEmail: r['official_email'] as String?,
        officeHours: r['office_hours'] as String?,
        officePlaceId: r['office_id'] as String?,
        officeName: r['office_name'] as String?,
        officeFloor: r['office_floor'] as int?,
        officeParentId: r['office_parent_id'] as String?,
        officeParentName: r['office_parent_name'] as String?,
      );
}

abstract class FacultyRepository {
  bool get isDemo;
  Future<List<Faculty>> search(String query);
  Future<Faculty?> get(String recordId);
}

/// Public faculty data with compatibility for deployments before the admin migrations.
class LiveFacultyRepository implements FacultyRepository {
  LiveFacultyRepository(this.config, {http.Client? client}) : _client = client ?? http.Client();
  final AppConfig config;
  final http.Client _client;
  static const columns = 'id,full_name,college_id,position_title,office_id';
  static const publicColumns = 'id,full_name,department,position_title,official_email,office_hours,college_name,college_code,office_id,office_name,office_floor,office_parent_id,office_parent_name';
  static const published = 'status=eq.verified';
  static const pageSize = 500;

  @override
  bool get isDemo => false;

  /// public.faculty (0002): the columns that migration grants to students. RLS returns verified rows only.
  static const columns0002 = 'id,full_name,department,college_id,office_id,official_email,office_hours,verified_at';

  Future<http.Response> _fetch(String pathAndQuery) async {
    try {
      return await _client.get(Uri.parse('${config.restBase}/$pathAndQuery'), headers: {'apikey': config.supabasePublishableKey, 'Accept': 'application/json'});
    } catch (_) {
      throw PlacesException('network error');
    }
  }

  List<Map<String, dynamic>> _rows(http.Response r) {
    if (r.statusCode != 200) throw PlacesException('HTTP ${r.statusCode}');
    return (jsonDecode(r.body) as List).cast<Map<String, dynamic>>();
  }

  Future<List<Faculty>> _pages(http.Response first, String query) async {
    var page = _rows(first);
    final results = page.map(Faculty.fromRow).toList();
    for (var offset = pageSize; page.length == pageSize; offset += pageSize) {
      page = _rows(await _fetch('$query&offset=$offset'));
      results.addAll(page.map(Faculty.fromRow));
    }
    return results;
  }

  Future<List<Faculty>> _get(String term, {String? id}) async {
    final idFilter = id == null ? '' : '&id=eq.$id';
    final search = term.isEmpty ? '' : '&or=(full_name.ilike.*$term*,position_title.ilike.*$term*,official_email.ilike.*$term*)';
    final publicQuery = 'wayfinder_faculty?select=$publicColumns$idFilter$search&order=full_name.asc,id.asc&limit=${id == null ? pageSize : 1}';
    final public = await _fetch('$publicQuery&offset=0');
    if (public.statusCode != 404) return _pages(public, publicQuery);

    final filter = term.isEmpty ? '' : '&full_name=ilike.*$term*';
    final directory = 'faculty_directory?select=$columns&$published$filter$idFilter&order=full_name.asc,id.asc&limit=$pageSize';
    final first = await _fetch('$directory&offset=0');
    if (first.statusCode != 404) {
      final missingColumns = first.statusCode == 400 && first.body.contains('"42703"');
      if (missingColumns) {
        final legacyId = id == null ? '' : '&record_id=eq.$id';
        final legacy = await _fetch('faculty_directory?select=record_id,full_name,college_unit,college_code,department,position_title&is_published=eq.true&review_status=eq.verified$filter$legacyId&order=full_name.asc,record_id.asc&limit=100');
        return _rows(legacy).map(Faculty.fromRow).toList();
      }
      return _pages(first, directory);
    }
    final rows = _rows(await _fetch('faculty?select=$columns0002$filter$idFilter&order=full_name.asc,id.asc&limit=100'));
    final ids = {for (final r in rows) ...[r['office_id'], r['college_id']]}.whereType<String>().toList();
    final visible = <String, Map<String, dynamic>>{};
    if (ids.isNotEmpty) {
      final list = ids.map((i) => '"${i.replaceAll(RegExp(r'[",()\\]'), '')}"').join(',');
      for (final p in _rows(await _fetch('places?select=id,kind,name,floor,short_name,parent:parent_id(id,name)&id=in.(${Uri.encodeQueryComponent(list)})&status=eq.verified'))) {
        visible[p['id'] as String] = p;
      }
    }
    return rows.map((r) {
      final linkedOffice = visible[r['office_id']];
      final office = ['office', 'room'].contains(linkedOffice?['kind']) ? linkedOffice : null;
      return Faculty(
          recordId: r['id'] as String,
          fullName: r['full_name'] as String,
          department: r['department'] as String?,
          collegeUnit: visible[r['college_id']]?['name'] as String?,
          collegeCode: visible[r['college_id']]?['short_name'] as String?,
          officialEmail: r['official_email'] as String?,
          officeHours: r['office_hours'] as String?,
          officePlaceId: office?['id'] as String?,
          officeName: office?['name'] as String?,
          officeFloor: office?['floor'] as int?,
          officeParentId: office?['parent']?['id'] as String?,
          officeParentName: office?['parent']?['name'] as String?,
      );
    }).toList();
  }

  @override
  Future<List<Faculty>> search(String query) {
    final name = query.replaceAll(RegExp(r'[*,()\\]'), ' ').trim();
    return _get(Uri.encodeQueryComponent(name));
  }

  @override
  Future<Faculty?> get(String recordId) async => (await _get('', id: Uri.encodeQueryComponent(recordId))).firstOrNull;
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
