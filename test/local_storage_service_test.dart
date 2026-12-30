import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loc_ai_drive/models/app_settings.dart';
import 'package:loc_ai_drive/models/location_entry.dart';
import 'package:loc_ai_drive/services/local_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory tempDir;
  late LocalStorageService storage;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('loc_ai_drive_test_');
    storage = LocalStorageService(storageDirectory: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('LocationEntry CRUD, sync marking, and persistence round-trip', () async {
    final e1 = LocationEntry(
      id: 'id_1',
      timestampUtc: DateTime.utc(2026, 12, 30, 10, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.55052,
      longitude: -46.633308,
      address: 'Centro, São Paulo',
    );
    final e2 = LocationEntry(
      id: 'id_2',
      timestampUtc: DateTime.utc(2026, 12, 30, 11, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.561414,
      longitude: -46.655881,
      address: 'Av. Paulista, São Paulo',
    );

    expect(await storage.loadEntries(), isEmpty);

    await storage.addEntry(e1);
    await storage.addEntry(e2);

    var loaded = await storage.loadEntries();
    expect(loaded.length, 2);
    expect(loaded.first.id, 'id_2'); // Sorted newest first.

    await storage.updateEntry(e2.copyWith(note: 'Trabalho'));
    loaded = await storage.loadEntries();
    expect(loaded.first.note, 'Trabalho');

    final syncTime = DateTime.utc(2026, 12, 30, 11, 5);
    await storage.markAllSynced(syncTime);
    loaded = await storage.loadEntries();
    expect(loaded.every((e) => e.syncedToDrive), isTrue);
    expect(loaded.first.lastSyncAttemptUtc, syncTime);

    await storage.deleteEntry('id_1');
    loaded = await storage.loadEntries();
    expect(loaded.length, 1);
    expect(loaded.first.id, 'id_2');

    await storage.clearAll();
    expect(await storage.loadEntries(), isEmpty);
  });

  test('AppSettings round-trip clamps intervalMinutes >= 15', () async {
    const initial = AppSettings(
      trackingEnabled: true,
      intervalMinutes: 5, // Should clamp to 15.
      wifiOnly: true,
      minDistanceMeters: 100,
      driveFolderName: 'Minha_Pasta_IA',
      driveFolderId: 'folder_123',
      exportCurrentJson: true,
      exportHistoryJsonl: false,
      exportSummaryMarkdown: true,
      summaryMaxEntries: 200,
      deviceLabel: 'Moto G',
    );

    await storage.saveSettings(initial);
    final loaded = await storage.loadSettings(reload: true);

    expect(loaded.trackingEnabled, isTrue);
    expect(loaded.intervalMinutes, 15);
    expect(loaded.wifiOnly, isTrue);
    expect(loaded.minDistanceMeters, 100);
    expect(loaded.driveFolderName, 'Minha_Pasta_IA');
    expect(loaded.driveFolderId, 'folder_123');
    expect(loaded.exportCurrentJson, isTrue);
    expect(loaded.exportHistoryJsonl, isFalse);
    expect(loaded.exportSummaryMarkdown, isTrue);
    expect(loaded.summaryMaxEntries, 200);
    expect(loaded.deviceLabel, 'Moto G');
  });
}
