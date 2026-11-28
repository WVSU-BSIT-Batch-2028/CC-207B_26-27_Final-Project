import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../core/config.dart';
import 'places_repository.dart' show PlacesException;

/// A row from public.faculty_directory (verified only). The live view exposes college_id codes,
/// office_id and no department, so collegeUnit/department stay null until the view adds them.
class Faculty {
  const Faculty({required this.recordId, required this.fullName, this.collegeUnit, this.collegeCode, this.department, this.positionTitle, this.officePlaceId, this.isDemo = false});
  final String recordId;
  final String fullName;
  final String? collegeUnit, collegeCode, department, positionTitle;
  /// Set from the live office_id column (a places.id).
  final String? officePlaceId;
  final bool isDemo;

  factory Faculty.fromRow(Map<String, dynamic> r) => Faculty(
        recordId: '${r['id']}',
        fullName: r['full_name'] as String,
        collegeCode: r['college_id'] as String?,
        positionTitle: r['position_title'] as String?,
        officePlaceId: r['office_id'] as String?,
      );
}

abstract class FacultyRepository {
  bool get isDemo;
  Future<List<Faculty>> search(String query);
  Future<Faculty?> get(String recordId);
}

/// Named columns only (never select=*); publication rule: status = 'verified'. Pages through every match.
class LiveFacultyRepository implements FacultyRepository {
  LiveFacultyRepository(this.config, {http.Client? client}) : _client = client ?? http.Client();
  final AppConfig config;
  final http.Client _client;
  static const columns = 'id,full_name,college_id,position_title,office_id';
  static const published = 'status=eq.verified';
  static const pageSize = 500;

  @override
  bool get isDemo => false;

  Future<List<Faculty>> _get(String filter) async {
    final out = <Faculty>[];
    for (var offset = 0; ; offset += pageSize) {
      // Stable order (name, then id) so pages don't skip or repeat rows that share a name.
      final uri = Uri.parse('${config.restBase}/faculty_directory?select=$columns&$published$filter&order=full_name.asc,id.asc&limit=$pageSize&offset=$offset');
      final http.Response res;
      try {
        res = await _client.get(uri, headers: {'apikey': config.supabasePublishableKey, 'Accept': 'application/json'});
      } catch (_) {
        throw PlacesException('network error');
      }
      if (res.statusCode != 200) throw PlacesException('HTTP ${res.statusCode}');
      final rows = (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
      out.addAll(rows.map(Faculty.fromRow));
      if (rows.length < pageSize) break;
    }
    return out;
  }

  @override
  Future<List<Faculty>> search(String query) {
    final name = query.replaceAll(RegExp(r'[*,()\\]'), ' ').trim();
    return _get(name.isEmpty ? '' : '&full_name=ilike.*${Uri.encodeQueryComponent(name)}*');
  }

  @override
  Future<Faculty?> get(String recordId) async => (await _get('&id=eq.${Uri.encodeQueryComponent(recordId)}')).firstOrNull;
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
            department: f['department'], positionTitle: f['positionTitle'], officePlaceId: f['officePlaceId'], isDemo: true,
          ))
      .toList();

  @override
  Future<List<Faculty>> search(String query) async {
    final q = query.trim().toLowerCase();
    return (await _visible()).where((f) => f.fullName.toLowerCase().contains(q)).toList();
  }

  @override
  Future<Faculty?> get(String recordId) async => (await _visible()).where((f) => f.recordId == recordId).firstOrNull;
}

FacultyRepository createFacultyRepository(AppConfig config) => config.isLive ? LiveFacultyRepository(config) : DemoFacultyRepository();
