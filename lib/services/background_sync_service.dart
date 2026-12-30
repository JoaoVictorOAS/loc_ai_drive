import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../models/app_settings.dart';
import 'google_drive_service.dart';
import 'local_storage_service.dart';
import 'location_service.dart';

const String kPeriodicSyncUniqueName = 'com.locaidrive.periodicLocationSync';
const String kPeriodicSyncTaskName = 'locAiPeriodicSyncTask';

@pragma('vm:entry-point')
void locAiCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();

    try {
      final storage = LocalStorageService();
      final settings = await storage.loadSettings(reload: true);
      if (!settings.trackingEnabled) {
        return true;
      }

      final locationService = LocationService();
      final existingEntries = await storage.loadEntries();

      final newEntry = await locationService.captureCurrentLocation(
        source: 'background',
        ensurePermission: false,
      );

      if (settings.minDistanceMeters > 0 && existingEntries.isNotEmpty) {
        final latest = existingEntries.first;
        final movedMeters = locationService.distanceBetween(
          latest.latitude,
          latest.longitude,
          newEntry.latitude,
          newEntry.longitude,
        );
        if (movedMeters < settings.minDistanceMeters) {
          return true;
        }
      }

      final updatedEntries = await storage.addEntry(newEntry);

      final driveService = GoogleDriveService();
      final syncResult = await driveService.syncToDrive(
        entries: updatedEntries,
        settings: settings,
        interactive: false,
      );

      final nowUtc = DateTime.now().toUtc();
      if (syncResult.success) {
        if (syncResult.folderId != null &&
            syncResult.folderId != settings.driveFolderId) {
          await storage.saveSettings(
            settings.copyWith(driveFolderId: syncResult.folderId),
          );
        }
        await storage.markAllSynced(nowUtc);
      } else {
        await storage.recordSyncError(
          newEntry.id,
          syncResult.errorMessage ?? 'Falha na sincronização em segundo plano.',
          nowUtc,
        );
      }
      return true;
    } catch (_) {
      // Return true so the OS keeps the periodic schedule alive instead of
      // aggressively backing off on transient GPS/network conditions.
      return true;
    }
  });
}

class BackgroundSyncService {
  const BackgroundSyncService();

  bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<void> initialize() async {
    if (!isSupported) return;
    await Workmanager().initialize(locAiCallbackDispatcher);
  }

  Future<void> applySchedule(AppSettings settings) async {
    if (!isSupported) return;

    if (!settings.trackingEnabled) {
      await cancelAll();
      return;
    }

    final frequency = Duration(minutes: max(15, settings.intervalMinutes));
    await Workmanager().registerPeriodicTask(
      kPeriodicSyncUniqueName,
      kPeriodicSyncTaskName,
      frequency: frequency,
      initialDelay: frequency,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
      constraints: Constraints(
        networkType: settings.wifiOnly
            ? NetworkType.unmetered
            : NetworkType.connected,
      ),
    );
  }

  Future<void> cancelAll() async {
    if (!isSupported) return;
    await Workmanager().cancelByUniqueName(kPeriodicSyncUniqueName);
  }
}
