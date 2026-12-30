import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../models/app_settings.dart';
import '../models/location_entry.dart';
import 'ai_formatter.dart';

class DriveAccountInfo {
  const DriveAccountInfo({
    required this.email,
    this.displayName,
    this.photoUrl,
  });

  final String email;
  final String? displayName;
  final String? photoUrl;
}

class DriveSyncResult {
  const DriveSyncResult({
    required this.success,
    this.folderId,
    this.uploadedFiles = const <String>[],
    this.errorMessage,
  });

  final bool success;
  final String? folderId;
  final List<String> uploadedFiles;
  final String? errorMessage;
}

class _BearerAuthHttpClient extends http.BaseClient {
  _BearerAuthHttpClient(this._accessToken, {http.Client? inner})
    : _inner = inner ?? http.Client();

  final String _accessToken;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_accessToken';
    request.headers['X-Goog-AuthUser'] = '0';
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
  }
}

class GoogleDriveService {
  GoogleDriveService();

  static const List<String> _scopes = <String>[drive.DriveApi.driveFileScope];
  static const String _clientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const String _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '953363796610-ju7ic08nuigt6rt6kkc6bgv4vta9q8v9.apps.googleusercontent.com',
  );

  bool _initialized = false;
  GoogleSignInAccount? _currentAccount;

  GoogleSignInAccount? get currentAccount => _currentAccount;

  DriveAccountInfo? get accountInfo {
    final account = _currentAccount;
    if (account == null) return null;
    return DriveAccountInfo(
      email: account.email,
      displayName: account.displayName,
      photoUrl: account.photoUrl,
    );
  }

  Future<void> initialize() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(
      clientId: _clientId.trim().isEmpty ? null : _clientId.trim(),
      serverClientId:
          _serverClientId.trim().isEmpty ? null : _serverClientId.trim(),
    );
    _initialized = true;
  }

  Future<DriveAccountInfo?> restoreSession() async {
    await initialize();
    try {
      final future = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (future != null) {
        _currentAccount = await future;
      }
      if (_currentAccount != null) {
        await _currentAccount!.authorizationClient.authorizationForScopes(
          _scopes,
        );
      }
      return accountInfo;
    } catch (_) {
      return null;
    }
  }

  Future<DriveAccountInfo> signIn() async {
    await initialize();
    final account = await GoogleSignIn.instance.authenticate(
      scopeHint: _scopes,
    );
    // Explicitly obtain client authorization for the Drive file scope.
    await account.authorizationClient.authorizeScopes(_scopes);
    _currentAccount = account;
    return DriveAccountInfo(
      email: account.email,
      displayName: account.displayName,
      photoUrl: account.photoUrl,
    );
  }

  Future<void> signOut() async {
    await initialize();
    await GoogleSignIn.instance.signOut();
    _currentAccount = null;
  }

  Future<String?> _getAccessToken({required bool interactive}) async {
    await initialize();

    var account = _currentAccount;
    if (account == null) {
      final silentFuture =
          GoogleSignIn.instance.attemptLightweightAuthentication();
      if (silentFuture != null) {
        try {
          account = await silentFuture;
          _currentAccount = account;
        } catch (_) {
          account = null;
        }
      }
    }

    if (account != null) {
      final existing = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      if (existing != null) {
        return existing.accessToken;
      }
      if (interactive) {
        final granted = await account.authorizationClient.authorizeScopes(
          _scopes,
        );
        return granted.accessToken;
      }
      return null;
    }

    // Fallback: try global authorization client without a cached account.
    final silentGlobal = await GoogleSignIn.instance.authorizationClient
        .authorizationForScopes(_scopes);
    if (silentGlobal != null) {
      return silentGlobal.accessToken;
    }
    if (interactive) {
      final grantedGlobal = await GoogleSignIn.instance.authorizationClient
          .authorizeScopes(_scopes);
      return grantedGlobal.accessToken;
    }
    return null;
  }

  Future<DriveSyncResult> syncToDrive({
    required List<LocationEntry> entries,
    required AppSettings settings,
    bool interactive = false,
  }) async {
    if (!settings.hasAnyExportEnabled) {
      return const DriveSyncResult(
        success: false,
        errorMessage:
            'Nenhum formato de arquivo está ativado nas configurações.',
      );
    }
    if (entries.isEmpty) {
      return const DriveSyncResult(
        success: false,
        errorMessage: 'Não há registros de localização para enviar ao Drive.',
      );
    }

    String? token;
    try {
      token = await _getAccessToken(interactive: interactive);
    } catch (e) {
      return DriveSyncResult(
        success: false,
        errorMessage: 'Falha ao autorizar o Google Drive: $e',
      );
    }

    if (token == null || token.isEmpty) {
      return const DriveSyncResult(
        success: false,
        errorMessage:
            'Sessão do Google Drive indisponível. Abra o app e conecte sua conta novamente.',
      );
    }

    final authClient = _BearerAuthHttpClient(token);
    try {
      final api = drive.DriveApi(authClient);
      final folderId = await _ensureFolder(
        api,
        folderName: settings.cleanFolderName,
        cachedFolderId: settings.driveFolderId,
      );

      final sortedDesc = List<LocationEntry>.from(entries)
        ..sort((a, b) => b.timestampUtc.compareTo(a.timestampUtc));
      final latest = sortedDesc.first;

      final uploaded = <String>[];

      if (settings.exportCurrentJson) {
        final content = AiContextFormatter.buildCurrentLocationJson(
          latest,
          settings: settings,
          totalEntries: sortedDesc.length,
        );
        await _upsertTextFile(
          api,
          folderId: folderId,
          fileName: AiContextFormatter.currentJsonFileName,
          mimeType: 'application/json',
          content: content,
        );
        uploaded.add(AiContextFormatter.currentJsonFileName);
      }

      if (settings.exportHistoryJsonl) {
        final content = AiContextFormatter.buildHistoryJsonl(sortedDesc);
        await _upsertTextFile(
          api,
          folderId: folderId,
          fileName: AiContextFormatter.historyJsonlFileName,
          mimeType: 'application/x-ndjson',
          content: content,
        );
        uploaded.add(AiContextFormatter.historyJsonlFileName);
      }

      if (settings.exportSummaryMarkdown) {
        final content = AiContextFormatter.buildSummaryMarkdown(
          sortedDesc,
          settings: settings,
        );
        await _upsertTextFile(
          api,
          folderId: folderId,
          fileName: AiContextFormatter.summaryMarkdownFileName,
          mimeType: 'text/markdown',
          content: content,
        );
        uploaded.add(AiContextFormatter.summaryMarkdownFileName);
      }

      return DriveSyncResult(
        success: true,
        folderId: folderId,
        uploadedFiles: uploaded,
      );
    } on drive.DetailedApiRequestError catch (e) {
      if (e.status == 401 && _currentAccount != null) {
        try {
          await _currentAccount!.authorizationClient.clearAuthorizationToken(
            accessToken: token,
          );
        } catch (_) {}
      }
      return DriveSyncResult(
        success: false,
        errorMessage: 'Erro da API do Google Drive (${e.status}): ${e.message}',
      );
    } catch (e) {
      return DriveSyncResult(
        success: false,
        errorMessage: 'Erro ao sincronizar com o Google Drive: $e',
      );
    } finally {
      authClient.close();
    }
  }

  Future<String> _ensureFolder(
    drive.DriveApi api, {
    required String folderName,
    String? cachedFolderId,
  }) async {
    if (cachedFolderId != null && cachedFolderId.trim().isNotEmpty) {
      try {
        final existing =
            await api.files.get(
                  cachedFolderId,
                  $fields: 'id, name, trashed, mimeType',
                )
                as drive.File;
        if (existing.id != null &&
            existing.trashed != true &&
            existing.mimeType == 'application/vnd.google-apps.folder' &&
            existing.name == folderName) {
          return existing.id!;
        }
      } catch (_) {
        // Folder missing, renamed, or inaccessible — search or recreate below.
      }
    }

    final escapedName = folderName.replaceAll("'", "\\'");
    final listResult = await api.files.list(
      q: "name = '$escapedName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      pageSize: 1,
      $fields: 'files(id, name)',
    );

    if (listResult.files != null && listResult.files!.isNotEmpty) {
      final id = listResult.files!.first.id;
      if (id != null && id.isNotEmpty) {
        return id;
      }
    }

    final folderMetadata = drive.File()
      ..name = folderName
      ..mimeType = 'application/vnd.google-apps.folder'
      ..description =
          'Pasta de contexto de localização gerada pelo LocAI Drive para consumo por modelos de IA.';

    final created = await api.files.create(folderMetadata, $fields: 'id');
    final createdId = created.id;
    if (createdId == null || createdId.isEmpty) {
      throw StateError('O Google Drive não retornou o ID da pasta criada.');
    }
    return createdId;
  }

  Future<void> _upsertTextFile(
    drive.DriveApi api, {
    required String folderId,
    required String fileName,
    required String mimeType,
    required String content,
  }) async {
    final bytes = utf8.encode(content);
    final media = drive.Media(
      Stream<List<int>>.value(bytes),
      bytes.length,
      contentType: '$mimeType; charset=utf-8',
    );

    final escapedName = fileName.replaceAll("'", "\\'");
    final existingList = await api.files.list(
      q: "name = '$escapedName' and '$folderId' in parents and trashed = false",
      spaces: 'drive',
      pageSize: 1,
      $fields: 'files(id, name)',
    );

    final existingId =
        (existingList.files != null && existingList.files!.isNotEmpty)
        ? existingList.files!.first.id
        : null;

    if (existingId != null && existingId.isNotEmpty) {
      final updateMetadata = drive.File()
        ..name = fileName
        ..mimeType = mimeType;
      await api.files.update(
        updateMetadata,
        existingId,
        uploadMedia: media,
        $fields: 'id, modifiedTime',
      );
      return;
    }

    final createMetadata = drive.File()
      ..name = fileName
      ..mimeType = mimeType
      ..parents = <String>[folderId];

    await api.files.create(
      createMetadata,
      uploadMedia: media,
      $fields: 'id, modifiedTime',
    );
  }
}
