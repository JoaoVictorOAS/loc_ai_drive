import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:loc_ai_drive/main.dart';
import 'package:loc_ai_drive/models/app_settings.dart';
import 'package:loc_ai_drive/models/location_entry.dart';
import 'package:loc_ai_drive/services/background_sync_service.dart';
import 'package:loc_ai_drive/services/google_drive_service.dart';
import 'package:loc_ai_drive/services/local_storage_service.dart';
import 'package:loc_ai_drive/services/location_service.dart';
import 'package:loc_ai_drive/state/app_controller.dart';

class _InMemoryStorageService extends LocalStorageService {
  List<LocationEntry> items = <LocationEntry>[
    LocationEntry(
      id: 'seed_1',
      timestampUtc: DateTime.utc(2026, 12, 30, 12, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.561414,
      longitude: -46.655881,
      accuracyMeters: 10,
      neighborhood: 'Bela Vista',
      city: 'São Paulo',
      state: 'SP',
      address: 'Av. Paulista, 1578, São Paulo - SP',
      note: 'Reunião',
      source: 'manual',
      syncedToDrive: false,
    ),
  ];
  AppSettings settings = const AppSettings(intervalMinutes: 60);

  @override
  Future<List<LocationEntry>> loadEntries() async => List.of(items);

  @override
  Future<void> saveEntries(List<LocationEntry> entries) async {
    items = List.of(entries);
  }

  @override
  Future<List<LocationEntry>> addEntry(LocationEntry entry) async {
    items = <LocationEntry>[entry, ...items];
    return List.of(items);
  }

  @override
  Future<List<LocationEntry>> updateEntry(LocationEntry updated) async {
    items = items.map((e) => e.id == updated.id ? updated : e).toList();
    return List.of(items);
  }

  @override
  Future<List<LocationEntry>> deleteEntry(String id) async {
    items = items.where((e) => e.id != id).toList();
    return List.of(items);
  }

  @override
  Future<List<LocationEntry>> markAllSynced(DateTime syncTimeUtc) async {
    items = items
        .map(
          (e) => e.copyWith(
            syncedToDrive: true,
            lastSyncAttemptUtc: syncTimeUtc,
            clearSyncError: true,
          ),
        )
        .toList();
    return List.of(items);
  }

  @override
  Future<List<LocationEntry>> recordSyncError(
    String entryId,
    String errorMessage,
    DateTime attemptUtc,
  ) async {
    return List.of(items);
  }

  @override
  Future<void> clearAll() async {
    items = <LocationEntry>[];
  }

  @override
  Future<AppSettings> loadSettings({bool reload = false}) async => settings;

  @override
  Future<void> saveSettings(AppSettings newSettings) async {
    settings = newSettings;
  }
}

class _FakeLocationService extends LocationService {
  @override
  Future<LocationServiceStatus> checkStatus() async =>
      const LocationServiceStatus(
        serviceEnabled: true,
        permission: LocationPermission.always,
      );

  @override
  Future<LocationServiceStatus> requestForegroundPermission() => checkStatus();

  @override
  Future<LocationEntry> captureCurrentLocation({
    String source = 'manual',
    String? note,
    bool ensurePermission = true,
  }) async {
    return LocationEntry(
      id: 'captured_1',
      timestampUtc: DateTime.utc(2026, 12, 30, 13, 0),
      timezoneOffsetMinutes: -180,
      latitude: -23.55052,
      longitude: -46.633308,
      city: 'São Paulo',
      address: 'Praça da Sé, São Paulo - SP',
      note: note,
      source: source,
    );
  }
}

class _FakeDriveService extends GoogleDriveService {
  @override
  Future<void> initialize() async {}

  @override
  Future<DriveAccountInfo?> restoreSession() async => null;
}

class _FakeBackgroundSyncService extends BackgroundSyncService {
  const _FakeBackgroundSyncService();

  @override
  bool get isSupported => false;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> applySchedule(AppSettings settings) async {}

  @override
  Future<void> cancelAll() async {}
}

void main() {
  testWidgets('Navigates across all 3 tabs cleanly at 360x800 and shows AI prompt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = AppController(
      storageService: _InMemoryStorageService(),
      locationService: _FakeLocationService(),
      driveService: _FakeDriveService(),
      backgroundSyncService: const _FakeBackgroundSyncService(),
    );
    await controller.init(autoRefreshLocation: false);

    await tester.pumpWidget(
      LocAiDriveApp(
        controller: controller,
        autoInit: false,
        mapPlaceholderBuilder: (_) => const ColoredBox(color: Colors.teal),
      ),
    );
    await tester.pumpAndSettle();

    // Map tab is visible initially.
    expect(find.text('Capturar e Salvar'), findsOneWidget);
    expect(find.text('Atualizar GPS'), findsOneWidget);
    expect(find.text('Com nota'), findsOneWidget);
    expect(find.text('Pausado'), findsOneWidget);
    expect(find.text('Drive off'), findsOneWidget);

    // Navigate to History & AI tab.
    await tester.tap(find.text('Histórico & IA'));
    await tester.pumpAndSettle();
    expect(find.text('Histórico & Contexto IA'), findsOneWidget);
    expect(find.text('Sincronizar Drive'), findsOneWidget);
    expect(find.text('Bela Vista, São Paulo'), findsOneWidget);
    expect(find.text('Pré-visualizar Contexto IA'), findsOneWidget);

    // Open AI preview screen and verify tabs.
    await tester.tap(find.text('Pré-visualizar Contexto IA'));
    await tester.pumpAndSettle();
    expect(find.text('Contexto para Modelos de IA'), findsOneWidget);
    expect(find.text('location_summary.md'), findsWidgets);
    expect(find.text('current_location.json'), findsOneWidget);
    expect(find.text('location_history.jsonl'), findsOneWidget);

    // Back to HomeShell and navigate to Settings tab.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configurações'));
    await tester.pumpAndSettle();
    expect(find.text('Google Drive'), findsOneWidget);
    expect(find.text('Agendamento Automático'), findsOneWidget);
    expect(find.text('Conectar Google Drive'), findsOneWidget);

    // Scroll to the new AI prompt section in Settings.
    await tester.scrollUntilVisible(
      find.text('Prompt para sua IA'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Prompt para sua IA'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Copiar prompt para sua IA'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Copiar prompt para sua IA'), findsOneWidget);

    expect(tester.takeException(), isNull);
    controller.dispose();
  });
}
