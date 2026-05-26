// lib/services/sync_service.dart
// Google Drive sync — upload and download Password_vault.vault file.

import 'dart:typed_data';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'vault_service.dart';
import 'auth_service.dart';

class GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _client = http.Client();

  GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _client.send(request);
  }
}

class SyncService {
  static const _folderName = 'PasswordVault Backups';
  static const _fileName = 'Password_vault.vault';
  static const _scopes = [
    'https://www.googleapis.com/auth/drive.file',
    'email',
  ];

  static final _googleSignIn = GoogleSignIn(scopes: _scopes);

  static GoogleSignInAccount? _currentUser;
  static String? _folderId;
  static String? _fileId;

  // ─────────────────────────────────────────────────────────────────
  // Auth
  // ─────────────────────────────────────────────────────────────────

  static Future<bool> signIn() async {
    try {
      _currentUser = await _googleSignIn.signIn();
      return _currentUser != null;
    } catch (e) {
      return false;
    }
  }

  static Future<void> signOut() async {
    await _googleSignIn.signOut();
    _currentUser = null;
    _folderId = null;
    _fileId = null;
  }

  static bool get isSignedIn => _currentUser != null;
  static String? get userEmail => _currentUser?.email;

  static Future<drive.DriveApi?> _getDriveApi() async {
    final user = _currentUser ?? await _googleSignIn.signInSilently();
    if (user == null) return null;
    _currentUser = user;

    final auth = await user.authentication;
    final headers = {'Authorization': 'Bearer ${auth.accessToken}'};
    return drive.DriveApi(GoogleAuthClient(headers));
  }

  // ─────────────────────────────────────────────────────────────────
  // Folder
  // ─────────────────────────────────────────────────────────────────

  static Future<String> _getOrCreateFolder(drive.DriveApi api) async {
    if (_folderId != null) return _folderId!;

    final query =
        "mimeType='application/vnd.google-apps.folder' and name='$_folderName' and trashed=false";
    final result = await api.files.list(q: query, $fields: 'files(id,name)');
    final files = result.files ?? [];

    if (files.isNotEmpty) {
      _folderId = files.first.id!;
      return _folderId!;
    }

    // Create folder
    final folder = drive.File()
      ..name = _folderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder, $fields: 'id');
    _folderId = created.id!;
    return _folderId!;
  }

  // ─────────────────────────────────────────────────────────────────
  // Upload (Export local → Drive)
  // ─────────────────────────────────────────────────────────────────

  /// Upload current local vault to Google Drive.
  /// Returns a status message.
  static Future<String> uploadToDrive() async {
    final fernetKey = AuthService.instance.fernetKey;
    final salt = AuthService.instance.salt;
    if (fernetKey == null || salt == null) {
      return 'Not logged in to vault.';
    }

    try {
      final api = await _getDriveApi();
      if (api == null) return 'Not signed in to Google Drive.';

      // Generate vault file bytes
      final vaultBytes = await VaultService.exportVaultFile(fernetKey, salt);

      final folderId = await _getOrCreateFolder(api);
      final stream = Stream.fromIterable([vaultBytes]);
      final media = drive.Media(stream, vaultBytes.length);

      final fileMeta = drive.File()..name = _fileName;

      if (_fileId != null) {
        // Update existing file
        try {
          await api.files.update(fileMeta, _fileId!, uploadMedia: media);
          return 'Uploaded successfully ✓';
        } catch (_) {
          _fileId = null; // Fall through to create
        }
      }

      // Find existing file in folder or create new
      final query =
          "'$folderId' in parents and name='$_fileName' and trashed=false";
      final existing =
          await api.files.list(q: query, $fields: 'files(id)', orderBy: 'modifiedTime desc');
      final existingFiles = existing.files ?? [];

      if (existingFiles.isNotEmpty) {
        _fileId = existingFiles.first.id;
        final stream2 = Stream.fromIterable([vaultBytes]);
        final media2 = drive.Media(stream2, vaultBytes.length);
        await api.files.update(fileMeta, _fileId!, uploadMedia: media2);
      } else {
        fileMeta.parents = [folderId];
        final created = await api.files.create(fileMeta, uploadMedia: media, $fields: 'id');
        _fileId = created.id;
      }

      return 'Uploaded successfully ✓';
    } catch (e) {
      return 'Upload failed: $e';
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Download + Merge (Drive → local)
  // ─────────────────────────────────────────────────────────────────

  /// Download vault from Drive and merge into local DB.
  static Future<String> downloadAndMerge(String masterPassword) async {
    try {
      final api = await _getDriveApi();
      if (api == null) return 'Not signed in to Google Drive.';

      final folderId = await _getOrCreateFolder(api);

      // Find the vault file
      if (_fileId == null) {
        final query =
            "'$folderId' in parents and name='$_fileName' and trashed=false";
        final result = await api.files.list(
            q: query, $fields: 'files(id)', orderBy: 'modifiedTime desc');
        final files = result.files ?? [];
        if (files.isEmpty) return 'No backup found on Google Drive.';
        _fileId = files.first.id;
      }

      // Download
      final media =
          await api.files.get(_fileId!, downloadOptions: drive.DownloadOptions.fullMedia)
              as drive.Media;

      final chunks = <int>[];
      await for (final chunk in media.stream) {
        chunks.addAll(chunk);
      }
      final fileBytes = Uint8List.fromList(chunks);

      // Merge into local DB
      final count = await VaultService.importAndMerge(fileBytes, masterPassword);
      return 'Synced $count entries ✓';
    } catch (e) {
      return 'Sync failed: $e';
    }
  }
}
