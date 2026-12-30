import 'package:flutter/foundation.dart';

import '../models/app_settings.dart';
import '../models/location_entry.dart';
import '../services/background_sync_service.dart';
import '../services/google_drive_service.dart';
import '../services/local_storage_service.dart';
import '../services/location_service.dart';

class AppController extends ChangeNotifier {
  AppController({
    LocalStorageService? storageService,
    LocationService? locationService,
    GoogleDriveService? driveService,
    BackgroundSyncService? backgroundSyncService,
  }) : _storage = storageService ?? LocalStorageService(),
       _location = locationService ?? LocationService(),
       _drive = driveService ?? GoogleDriveService(),
       _backgroundSync =
           backgroundSyncService ?? const BackgroundSyncService();

  final LocalStorageService _storage;
  final LocationService _location;
  final GoogleDriveService _drive;
  final BackgroundSyncService _backgroundSync;

  List<LocationEntry> _entries = <LocationEntry>[];
  AppSettings _settings = const AppSettings();
  LocationEntry? _currentPositionEntry;
  DriveAccountInfo? _driveAccount;
  LocationServiceStatus? _permissionStatus;

  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _isSyncing = false;
  bool _isSigningIn = false;
  String? _lastError;
  String? _lastStatusMessage;

  List<LocationEntry> get entries => List<LocationEntry>.unmodifiable(_entries);
  AppSettings get settings => _settings;
  LocationEntry? get currentPositionEntry =>
      _currentPositionEntry ?? (_entries.isNotEmpty ? _entries.first : null);
  DriveAccountInfo? get driveAccount => _driveAccount;
  LocationServiceStatus? get permissionStatus => _permissionStatus;

  bool get isInitializing => _isInitializing;
  bool get isCapturing => _isCapturing;
  bool get isSyncing => _isSyncing;
  bool get isSigningIn => _isSigningIn;
  bool get isDriveConnected => _driveAccount != null;
  String? get lastError => _lastError;
  String? get lastStatusMessage => _lastStatusMessage;

  int get pendingSyncCount =>
      _entries.where((entry) => !entry.syncedToDrive).length;

  DateTime? get lastSyncedAtUtc {
    DateTime? latest;
    for (final entry in _entries) {
      if (entry.syncedToDrive && entry.lastSyncAttemptUtc != null) {
        if (latest == null || entry.lastSyncAttemptUtc!.isAfter(latest)) {
          latest = entry.lastSyncAttemptUtc;
        }
      }
    }
    return latest;
  }

  void clearMessages() {
    _lastError = null;
    _lastStatusMessage = null;
    notifyListeners();
  }

  Future<void> init({bool autoRefreshLocation = true}) async {
    _isInitializing = true;
    notifyListeners();

    try {
      _settings = await _storage.loadSettings();
      _entries = await _storage.loadEntries();
      if (_entries.isNotEmpty) {
        _currentPositionEntry = _entries.first;
      }

      try {
        _permissionStatus = await _location.checkStatus();
      } catch (_) {
        _permissionStatus = null;
      }

      try {
        _driveAccount = await _drive.restoreSession();
      } catch (_) {
        _driveAccount = null;
      }

      try {
        await _backgroundSync.applySchedule(_settings);
      } catch (_) {
        // Ignore on unsupported platforms or tests.
      }
    } finally {
      _isInitializing = false;
      notifyListeners();
    }

    if (autoRefreshLocation && (_permissionStatus?.isReady ?? false)) {
      await refreshLocationOnly(silent: true);
    }
  }

  Future<void> checkPermissions() async {
    try {
      _permissionStatus = await _location.checkStatus();
    } catch (e) {
      _lastError = 'Não foi possível verificar as permissões de GPS: $e';
    }
    notifyListeners();
  }

  Future<void> requestForegroundPermission() async {
    _lastError = null;
    try {
      _permissionStatus = await _location.requestForegroundPermission();
      if (_permissionStatus!.isReady) {
        await refreshLocationOnly(silent: true);
      }
    } catch (e) {
      _lastError = 'Erro ao solicitar permissão de localização: $e';
    }
    notifyListeners();
  }

  Future<void> requestAlwaysPermission() async {
    _lastError = null;
    try {
      _permissionStatus = await _location.requestAlwaysPermission();
      _lastStatusMessage = _permissionStatus!.hasAlwaysPermission
          ? 'Permissão "Sempre permitir" ativada!'
          : 'Selecione "Permitir o tempo todo" nas configurações do app.';
    } catch (e) {
      _lastError = 'Erro ao abrir configurações de permissão: $e';
    }
    notifyListeners();
  }

  Future<void> openLocationSettings() async {
    await _location.openLocationSettings();
  }

  Future<void> openAppSettings() async {
    await _location.openAppSettings();
  }

  Future<void> refreshLocationOnly({bool silent = false}) async {
    if (_isCapturing) return;
    _isCapturing = true;
    if (!silent) {
      _lastError = null;
      _lastStatusMessage = null;
    }
    notifyListeners();

    try {
      final status = await _location.requestForegroundPermission();
      _permissionStatus = status;
      if (!status.serviceEnabled) {
        if (!silent) {
          _lastError =
              'O GPS está desativado. Ative a localização do dispositivo.';
        }
        return;
      }
      if (!status.hasForegroundPermission) {
        if (!silent) {
          _lastError =
              'Permissão de localização negada. Conceda acesso para ver sua posição.';
        }
        return;
      }

      final entry = await _location.captureCurrentLocation(
        source: 'foreground',
        ensurePermission: false,
      );
      _currentPositionEntry = entry;
      if (!silent) {
        _lastStatusMessage = 'Localização atualizada: ${entry.shortLabel}';
      }
    } catch (e) {
      if (!silent) {
        _lastError = 'Erro ao obter localização: $e';
      }
    } finally {
      _isCapturing = false;
      notifyListeners();
    }
  }

  Future<void> captureAndSave({String? note}) async {
    if (_isCapturing) return;
    _isCapturing = true;
    _lastError = null;
    _lastStatusMessage = null;
    notifyListeners();

    try {
      final status = await _location.requestForegroundPermission();
      _permissionStatus = status;
      if (!status.serviceEnabled) {
        _lastError =
            'O GPS está desativado. Ative a localização do dispositivo.';
        return;
      }
      if (!status.hasForegroundPermission) {
        _lastError =
            'Permissão de localização negada. Conceda acesso para salvar.';
        return;
      }

      final entry = await _location.captureCurrentLocation(
        source: 'manual',
        note: note,
        ensurePermission: false,
      );
      _currentPositionEntry = entry;
      _entries = await _storage.addEntry(entry);
      _lastStatusMessage = 'Localização salva localmente!';
    } catch (e) {
      _lastError = 'Erro ao capturar localização: $e';
      return;
    } finally {
      _isCapturing = false;
      notifyListeners();
    }

    if (isDriveConnected) {
      await syncNow(interactive: false);
    }
  }

  Future<void> syncNow({bool interactive = true}) async {
    if (_isSyncing) return;
    if (_entries.isEmpty) {
      _lastError = 'Capture ao menos uma localização antes de enviar ao Drive.';
      notifyListeners();
      return;
    }

    _isSyncing = true;
    _lastError = null;
    _lastStatusMessage = null;
    notifyListeners();

    try {
      final result = await _drive.syncToDrive(
        entries: _entries,
        settings: _settings,
        interactive: interactive,
      );

      final nowUtc = DateTime.now().toUtc();
      if (result.success) {
        if (result.folderId != null &&
            result.folderId != _settings.driveFolderId) {
          _settings = _settings.copyWith(driveFolderId: result.folderId);
          await _storage.saveSettings(_settings);
        }
        _entries = await _storage.markAllSynced(nowUtc);
        _lastStatusMessage =
            'Sincronizado no Drive (${result.uploadedFiles.join(', ')})';
      } else {
        if (_entries.isNotEmpty) {
          _entries = await _storage.recordSyncError(
            _entries.first.id,
            result.errorMessage ?? 'Falha ao sincronizar com o Drive.',
            nowUtc,
          );
        }
        _lastError = result.errorMessage;
      }
    } catch (e) {
      _lastError = 'Erro inesperado ao sincronizar: $e';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> signInGoogle() async {
    if (_isSigningIn) return;
    _isSigningIn = true;
    _lastError = null;
    _lastStatusMessage = null;
    notifyListeners();

    try {
      _driveAccount = await _drive.signIn();
      _lastStatusMessage = 'Conectado como ${_driveAccount!.email}';
    } catch (e) {
      _lastError =
          'Não foi possível conectar ao Google Drive. Verifique a configuração OAuth no README. Detalhes: $e';
    } finally {
      _isSigningIn = false;
      notifyListeners();
    }
  }

  Future<void> signOutGoogle() async {
    _lastError = null;
    try {
      await _drive.signOut();
      _driveAccount = null;
      _lastStatusMessage = 'Conta Google desconectada.';
    } catch (e) {
      _lastError = 'Erro ao desconectar: $e';
    }
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings newSettings) async {
    final folderChanged =
        newSettings.cleanFolderName != _settings.cleanFolderName;
    final adjusted = folderChanged
        ? newSettings.copyWith(clearDriveFolderId: true)
        : newSettings;

    _settings = adjusted;
    await _storage.saveSettings(_settings);

    try {
      await _backgroundSync.applySchedule(_settings);
    } catch (e) {
      _lastError = 'Não foi possível atualizar o agendamento: $e';
    }

    notifyListeners();
  }

  Future<void> toggleTracking(bool enabled) async {
    if (enabled) {
      try {
        _permissionStatus = await _location.requestForegroundPermission();
      } catch (_) {}
    }

    final next = _settings.copyWith(trackingEnabled: enabled);
    await updateSettings(next);

    _lastStatusMessage = enabled
        ? 'Captura automática ativada (a cada ${_settings.intervalLabel}).'
        : 'Captura automática pausada.';
    notifyListeners();
  }

  Future<void> updateEntryNote(String id, String? note) async {
    final index = _entries.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : null;
    final updated = _entries[index].copyWith(
      note: cleanNote,
      clearNote: cleanNote == null,
      syncedToDrive: false,
    );
    _entries = await _storage.updateEntry(updated);
    if (_currentPositionEntry?.id == id) {
      _currentPositionEntry = updated;
    }
    _lastStatusMessage = 'Nota atualizada.';
    notifyListeners();
  }

  Future<void> deleteEntry(String id) async {
    _entries = await _storage.deleteEntry(id);
    if (_currentPositionEntry?.id == id) {
      _currentPositionEntry = _entries.isNotEmpty ? _entries.first : null;
    }
    _lastStatusMessage = 'Registro removido.';
    notifyListeners();
  }

  Future<void> clearAllEntries() async {
    await _storage.clearAll();
    _entries = <LocationEntry>[];
    _currentPositionEntry = null;
    _lastStatusMessage = 'Histórico local apagado.';
    notifyListeners();
  }
}
