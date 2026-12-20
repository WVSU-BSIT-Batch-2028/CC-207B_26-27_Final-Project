import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Persists non-sensitive JSON key-value payloads across app restarts.
///
/// Implementations must never be used to store plaintext auth credentials or
/// private caregiver journal text.
abstract class KeyValuePersistence {
  /// Reads a stored JSON object for [key], or returns `null` when absent.
  Future<Map<String, dynamic>?> readJson(String key);

  /// Persists [data] under [key].
  Future<void> writeJson(String key, Map<String, dynamic> data);

  /// Removes any persisted entry stored under [key].
  Future<void> deleteKey(String key);
}

/// In-memory [KeyValuePersistence] used in unit tests and web fallbacks.
class MemoryKeyValuePersistence implements KeyValuePersistence {
  /// Creates a [MemoryKeyValuePersistence] with optional [initialData].
  MemoryKeyValuePersistence({Map<String, Map<String, dynamic>>? initialData})
    : _store = initialData != null
          ? {
              for (final entry in initialData.entries)
                entry.key:
                    jsonDecode(jsonEncode(entry.value)) as Map<String, dynamic>,
            }
          : <String, Map<String, dynamic>>{};

  final Map<String, Map<String, dynamic>> _store;

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    final value = _store[key];
    if (value == null) return null;
    return jsonDecode(jsonEncode(value)) as Map<String, dynamic>;
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    _store[key] = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
  }

  @override
  Future<void> deleteKey(String key) async {
    _store.remove(key);
  }
}

/// File-backed [KeyValuePersistence] storing JSON files in app support storage.
class FileKeyValuePersistence implements KeyValuePersistence {
  /// Creates a [FileKeyValuePersistence] with an optional [directoryProvider].
  FileKeyValuePersistence({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;

  Future<File?> _resolveFile(String key) async {
    if (kIsWeb) return null;
    try {
      final dir = await _directoryProvider();
      final safeName = key.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      return File('${dir.path}/littlesteps_$safeName.json');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>?> readJson(String key) async {
    try {
      final file = await _resolveFile(key);
      if (file == null || !await file.exists()) return null;
      final contents = await file.readAsString();
      final decoded = jsonDecode(contents);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeJson(String key, Map<String, dynamic> data) async {
    try {
      final file = await _resolveFile(key);
      if (file == null) return;
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // Ignore storage errors so offline or restricted environments keep running.
    }
  }

  @override
  Future<void> deleteKey(String key) async {
    try {
      final file = await _resolveFile(key);
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore delete failures when no persisted file exists.
    }
  }
}
