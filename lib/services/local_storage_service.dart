import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';
import '../models/location_entry.dart';

class LocalStorageService {
  LocalStorageService({
    Directory? storageDirectory,
    SharedPreferences? preferences,
  }) : _customDirectory = storageDirectory,
       _customPreferences = preferences;

  static const String _locationsFileName = 'locations.json';
  static const String _settingsPrefsKey = 'loc_ai_drive_settings_v1';

  final Directory? _customDirectory;
  final SharedPreferences? _customPreferences;

  Future<SharedPreferences> _getPrefs({bool reload = false}) async {
    final prefs = _customPreferences ?? await SharedPreferences.getInstance();
    if (reload) {
      await prefs.reload();
    }
    return prefs;
  }

  Future<File> _getLocationsFile() async {
    final dir = _customDirectory ?? await getApplicationDocumentsDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}$_locationsFileName');
  }

  Future<List<LocationEntry>> loadEntries() async {
    try {
      final file = await _getLocationsFile();
      if (!await file.exists()) {
        return <LocationEntry>[];
      }
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return <LocationEntry>[];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return <LocationEntry>[];
      }
      final entries = decoded
          .whereType<Map<String, dynamic>>()
          .map(LocationEntry.fromJson)
          .toList();
      entries.sort((a, b) => b.timestampUtc.compareTo(a.timestampUtc));
      return entries;
    } catch (_) {
      return <LocationEntry>[];
    }
  }

  Future<void> saveEntries(List<LocationEntry> entries) async {
    final file = await _getLocationsFile();
    final sorted = List<LocationEntry>.from(entries)
      ..sort((a, b) => b.timestampUtc.compareTo(a.timestampUtc));
    final payload = jsonEncode(sorted.map((e) => e.toJson()).toList());

    final tempFile = File('${file.path}.tmp');
    await tempFile.writeAsString(payload, flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tempFile.rename(file.path);
  }

  Future<List<LocationEntry>> addEntry(LocationEntry entry) async {
    final current = await loadEntries();
    current.removeWhere((item) => item.id == entry.id);
    current.insert(0, entry);
    await saveEntries(current);
    return current;
  }

  Future<List<LocationEntry>> updateEntry(LocationEntry updated) async {
    final current = await loadEntries();
    final index = current.indexWhere((item) => item.id == updated.id);
    if (index == -1) {
      current.insert(0, updated);
    } else {
      current[index] = updated;
    }
    await saveEntries(current);
    return current;
  }

  Future<List<LocationEntry>> deleteEntry(String id) async {
    final current = await loadEntries();
    current.removeWhere((item) => item.id == id);
    await saveEntries(current);
    return current;
  }

  Future<List<LocationEntry>> markAllSynced(DateTime syncTimeUtc) async {
    final current = await loadEntries();
    final updated = current
        .map(
          (entry) => entry.copyWith(
            syncedToDrive: true,
            lastSyncAttemptUtc: syncTimeUtc.toUtc(),
            clearSyncError: true,
          ),
        )
        .toList();
    await saveEntries(updated);
    return updated;
  }

  Future<List<LocationEntry>> recordSyncError(
    String entryId,
    String errorMessage,
    DateTime attemptUtc,
  ) async {
    final current = await loadEntries();
    final updated = current.map((entry) {
      if (entry.id != entryId) return entry;
      return entry.copyWith(
        syncedToDrive: false,
        lastSyncAttemptUtc: attemptUtc.toUtc(),
        syncError: errorMessage,
      );
    }).toList();
    await saveEntries(updated);
    return updated;
  }

  Future<void> clearAll() async {
    final file = await _getLocationsFile();
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<AppSettings> loadSettings({bool reload = false}) async {
    try {
      final prefs = await _getPrefs(reload: reload);
      final raw = prefs.getString(_settingsPrefsKey);
      if (raw == null || raw.trim().isEmpty) {
        return const AppSettings();
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
      return const AppSettings();
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _getPrefs();
    await prefs.setString(_settingsPrefsKey, jsonEncode(settings.toJson()));
  }
}
