// lib/services/vault_service.dart
// Reads and writes the .vault file format (compatible with desktop backup.py).
//
// .vault file format (JSON):
// {
//   "salt_b64": "<base64 encoded 16-byte salt>",
//   "token_b64": "<base64 encoded Fernet-encrypted payload>"
// }
//
// Decrypted payload (JSON):
// {
//   "exported_at": "ISO datetime",
//   "entries": [
//     {
//       "id": 1,
//       "uuid": "<uuid>",
//       "service": "Google",
//       "data_b64": "<base64 Fernet token of the entry>",
//       "is_deleted": 0,
//       "updated_at": "ISO datetime"
//     }, ...
//   ],
//   "security_export": { ... }   ← ignored on mobile
// }

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'crypto_service.dart';
import 'database_service.dart';

({List<VaultFileEntry> entries, Uint8List fernetKey, Uint8List salt}) _decryptIsolate(Map<String, dynamic> args) {
  return VaultService.decryptVaultFile(args['bytes'] as Uint8List, args['pass'] as String);
}

class VaultFileEntry {
  final String uuid;
  final String service;
  final Uint8List dataBlob; // raw encrypted blob bytes
  final bool isDeleted;
  final String? updatedAt;

  VaultFileEntry({
    required this.uuid,
    required this.service,
    required this.dataBlob,
    required this.isDeleted,
    this.updatedAt,
  });
}

class VaultService {
  // ─────────────────────────────────────────────────────────────────
  // Decrypt .vault file → list of raw entries
  // ─────────────────────────────────────────────────────────────────

  /// Parse a .vault file [bytes] with [masterPassword].
  /// Returns the list of entries and the raw 32-byte fernet key.
  /// Throws if password is wrong or file is corrupted.
  static ({List<VaultFileEntry> entries, Uint8List fernetKey, Uint8List salt})
      decryptVaultFile(Uint8List fileBytes, String masterPassword) {
    // Parse outer JSON
    final outerJson = jsonDecode(utf8.decode(fileBytes)) as Map<String, dynamic>;
    final saltB64 = outerJson['salt_b64'] as String;
    final tokenB64 = outerJson['token_b64'] as String;

    // Decode salt and outer Fernet token
    final salt = base64.decode(saltB64);
    final outerTokenAscii = base64.decode(tokenB64);
    final outerToken = base64Url.decode(base64Url.normalize(String.fromCharCodes(outerTokenAscii)));

    // Derive key from master password + salt
    final fernetKeyBytes = CryptoService.deriveKey(masterPassword, Uint8List.fromList(salt));

    // Decrypt outer token to get the payload JSON
    late Uint8List payloadBytes;
    try {
      payloadBytes = CryptoService.fernetDecrypt(fernetKeyBytes, outerToken);
    } catch (e) {
      throw Exception('Invalid master password or corrupted vault file.');
    }

    // Parse inner payload
    final payload = jsonDecode(utf8.decode(payloadBytes)) as Map<String, dynamic>;
    final rawEntries = payload['entries'] as List<dynamic>? ?? [];

    // Convert each entry
    final entries = <VaultFileEntry>[];
    for (final item in rawEntries) {
      final map = item as Map<String, dynamic>;
      final dataB64 = map['data_b64'] as String? ?? '';
      final dataBytes = base64.decode(dataB64);

      entries.add(VaultFileEntry(
        uuid: map['uuid'] as String? ?? '',
        service: map['service'] as String? ?? '',
        dataBlob: Uint8List.fromList(dataBytes),
        isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
        updatedAt: map['updated_at'] as String?,
      ));
    }

    return (
      entries: entries,
      fernetKey: fernetKeyBytes,
      salt: Uint8List.fromList(salt),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Import (merge) vault file into local database
  // ─────────────────────────────────────────────────────────────────

  /// Import a .vault file and merge its contents into local DB.
  /// Returns the number of entries processed.
  static Future<int> importAndMerge(
    Uint8List fileBytes,
    String masterPassword,
  ) async {
    final result = await compute(_decryptIsolate, {'bytes': fileBytes, 'pass': masterPassword});
    final fernetKey = result.fernetKey;
    final salt = result.salt;
    final entries = result.entries;

    // Save salt for future use
    final dbService = DatabaseService.instance;
    await dbService.saveSalt(salt);

    // Merge each entry
    for (final entry in entries) {
      // Try to decrypt to get category/favorite info
      String category = 'All';
      bool isFavorite = false;

      try {
        final payload = CryptoService.decryptEntry(fernetKey, entry.dataBlob);
        category = payload['category'] as String? ?? 'All';
        isFavorite = payload['favorite'] == true;
      } catch (_) {}

      // If no UUID (legacy backup), generate a new one so it can be inserted
      final entryUuid = entry.uuid.isEmpty ? const Uuid().v4() : entry.uuid;

      await dbService.mergeEntry(
        uuid: entryUuid,
        service: entry.service,
        blob: entry.dataBlob,
        remoteUpdatedAt: entry.updatedAt,
        category: category,
        isFavorite: isFavorite,
        isDeleted: entry.isDeleted,
      );
    }

    return entries.length;
  }

  // ─────────────────────────────────────────────────────────────────
  // Export local database → .vault file bytes
  // ─────────────────────────────────────────────────────────────────

  /// Export all local entries to .vault file format bytes.
  /// Uses the same format as desktop backup.py so laptop can import it.
  static Future<Uint8List> exportVaultFile(
    Uint8List fernetKey,
    Uint8List salt,
  ) async {
    final dbService = DatabaseService.instance;
    final rows = await dbService.fetchAllForBackup();

    // Build entries list
    final exportList = <Map<String, dynamic>>[];
    for (final row in rows) {
      final blob = row['data'] as List<int>;
      exportList.add({
        'id': row['id'],
        'uuid': row['uuid'] ?? '',
        'service': row['service'] ?? '',
        'data_b64': base64.encode(blob),
        'is_deleted': row['is_deleted'] ?? 0,
        'updated_at': row['updated_at'] ?? '',
      });
    }

    // Inner payload JSON
    final innerPayload = jsonEncode({
      'exported_at': DateTime.now().toUtc().toIso8601String() + 'Z',
      'entries': exportList,
      'security_export': {},
    });
    final innerBytes = Uint8List.fromList(utf8.encode(innerPayload));

    // Encrypt the inner payload as a Fernet token
    final outerTokenRaw = CryptoService.fernetEncrypt(fernetKey, innerBytes);
    final outerTokenAscii = Uint8List.fromList(base64Url.encode(outerTokenRaw).codeUnits);

    // Build the wrapper JSON (matches desktop format exactly)
    final wrapper = jsonEncode({
      'salt_b64': base64.encode(salt),
      'token_b64': base64.encode(outerTokenAscii),
    });

    return Uint8List.fromList(utf8.encode(wrapper));
  }

  // ─────────────────────────────────────────────────────────────────
  // Verify master password
  // ─────────────────────────────────────────────────────────────────

  /// Quick verification: try to decrypt vault file with given password.
  /// Returns true if password is correct.
  static Future<bool> verifyPassword(Uint8List fileBytes, String masterPassword) async {
    try {
      await compute(_decryptIsolate, {'bytes': fileBytes, 'pass': masterPassword});
      return true;
    } catch (_) {
      return false;
    }
  }
}
