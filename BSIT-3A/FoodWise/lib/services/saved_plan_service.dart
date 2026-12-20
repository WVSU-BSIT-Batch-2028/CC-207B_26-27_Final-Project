import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/saved_meal_plan.dart';

/// Device-local snapshots, scoped to the authenticated account. Never imply
/// cloud sync, current availability, or actual spending from these snapshots.
class SavedPlanService {
  SavedPlanService({String? Function()? currentUser})
    : _currentUser =
          currentUser ?? (() => Supabase.instance.client.auth.currentUser?.id);
  final String? Function() _currentUser;
  static Future<void> _queue = Future.value();
  String get _id {
    final id = _currentUser();
    if (id == null || id.isEmpty) {
      throw StateError('Sign in to access saved plans.');
    }
    return id;
  }

  void _check(String owner) {
    if (_id != owner) {
      throw StateError('Your session changed. Please try again.');
    }
  }

  String _key(String owner) => 'foodwise.savedPlans.v1.$owner';
  List<SavedMealPlan> _decode(String? raw) {
    if (raw == null) return [];
    final json = jsonDecode(raw);
    if (json is! List) {
      throw const FormatException('Saved plans could not be read.');
    }
    return json
        .map((p) => SavedMealPlan.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList()
      ..sort((a, b) => b.day.compareTo(a.day));
  }

  Future<List<SavedMealPlan>> load() async {
    final owner = _id;
    await _queue;
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    _check(owner);
    return _decode(prefs.getString(_key(owner)));
  }

  Future<void> save(SavedMealPlan plan, {bool replace = false}) =>
      _mutate((plans) {
        // Revalidate snapshots before persisting, including budget and distinct IDs.
        final checked = SavedMealPlan.fromJson(plan.toJson());
        if (plans.any((p) => p.day == checked.day) && !replace) {
          throw StateError('A plan already exists for this date.');
        }
        return [...plans.where((p) => p.day != checked.day), checked];
      });
  Future<void> delete(String day) =>
      _mutate((plans) => plans.where((p) => p.day != day).toList());
  Future<void> _mutate(
    List<SavedMealPlan> Function(List<SavedMealPlan>) update,
  ) {
    final owner = _id;
    final operation = _queue.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      _check(owner);
      final next = update(_decode(prefs.getString(_key(owner))));
      final ok = await prefs.setString(
        _key(owner),
        jsonEncode(next.map((p) => p.toJson()).toList()),
      );
      _check(owner);
      if (!ok) throw StateError('Could not save on this device.');
    });
    _queue = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }
}
