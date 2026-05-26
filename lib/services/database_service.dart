// lib/services/database_service.dart
// Local SQLite database — mirrors the desktop vault.db schema.
// Uses UUIDs for cross-device merge sync.

import 'dart:typed_data';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/vault_entry.dart';
import 'crypto_service.dart';

class DatabaseService {
  static DatabaseService? _instance;
  static Database? _db;

  DatabaseService._();

  static DatabaseService get instance {
    _instance ??= DatabaseService._();
    return _instance!;
  }

  Future<Database> get database async {
    _db ??= await _initDB();
    return _db!;
  }

  // ─────────────────────────────────────────────────────────────────
  // Init
  // ─────────────────────────────────────────────────────────────────

  Future<Database> _initDB() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'vault.db');

    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS entries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            uuid TEXT UNIQUE,
            service TEXT,
            data BLOB,
            updated_at TEXT,
            is_deleted INTEGER DEFAULT 0,
            category TEXT DEFAULT 'All',
            is_favorite INTEGER DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE IF NOT EXISTS meta (
            k TEXT PRIMARY KEY,
            v BLOB
          )
        ''');
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Salt (stored in meta, loaded from .vault file on first import)
  // ─────────────────────────────────────────────────────────────────

  Future<void> saveSalt(Uint8List salt) async {
    final db = await database;
    await db.insert(
      'meta',
      {'k': 'kdf_salt', 'v': salt},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Uint8List?> loadSalt() async {
    final db = await database;
    final rows = await db.query('meta', where: 'k = ?', whereArgs: ['kdf_salt']);
    if (rows.isEmpty) return null;
    final v = rows.first['v'];
    if (v == null) return null;
    if (v is Uint8List) return v;
    if (v is List<int>) return Uint8List.fromList(v);
    return null;
  }

  // ─────────────────────────────────────────────────────────────────
  // CRUD
  // ─────────────────────────────────────────────────────────────────

  /// Fetch all active (non-deleted) entries — returns raw rows with blob
  Future<List<Map<String, dynamic>>> fetchAllRaw() async {
    final db = await database;
    return db.query(
      'entries',
      where: 'is_deleted = 0 OR is_deleted IS NULL',
      orderBy: 'id DESC',
    );
  }

  /// Fetch all entries including deleted (for backup export)
  Future<List<Map<String, dynamic>>> fetchAllForBackup() async {
    final db = await database;
    return db.query('entries', orderBy: 'id ASC');
  }

  /// Fetch and decrypt all active entries
  Future<List<VaultEntry>> fetchAllEntries(Uint8List fernetKey) async {
    final rows = await fetchAllRaw();
    final entries = <VaultEntry>[];
    for (final row in rows) {
      try {
        final blob = row['data'] as List<int>;
        final payload = CryptoService.decryptEntry(
          fernetKey,
          Uint8List.fromList(blob),
        );
        final entry = VaultEntry.fromPayload(
          payload,
          id: row['id'] as int?,
          uuid: row['uuid'] as String? ?? '',
          isDeleted: (row['is_deleted'] as int? ?? 0) == 1,
          updatedAt: row['updated_at'] != null
              ? DateTime.tryParse(row['updated_at'] as String)
              : null,
        );
        entries.add(entry);
      } catch (_) {
        // Skip corrupted entries
      }
    }
    return entries;
  }

  /// Add a new entry — auto-generates UUID if not provided
  Future<int> addEntry(Uint8List fernetKey, VaultEntry entry) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    final payload = entry.toPayload()..['updated_at'] = now;
    final blob = CryptoService.encryptEntry(fernetKey, payload);

    return db.insert('entries', {
      'uuid': entry.uuid,
      'service': entry.service,
      'data': blob,
      'updated_at': now,
      'is_deleted': 0,
      'category': entry.category,
      'is_favorite': entry.isFavorite ? 1 : 0,
    });
  }

  /// Update an existing entry (preserves UUID)
  Future<void> updateEntry(Uint8List fernetKey, VaultEntry entry) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    final payload = entry.toPayload()..['updated_at'] = now;
    final blob = CryptoService.encryptEntry(fernetKey, payload);

    await db.update(
      'entries',
      {
        'service': entry.service,
        'data': blob,
        'updated_at': now,
        'category': entry.category,
        'is_favorite': entry.isFavorite ? 1 : 0,
      },
      where: 'uuid = ?',
      whereArgs: [entry.uuid],
    );
  }

  /// Soft delete (moves to recycle bin)
  Future<void> softDeleteEntry(String uuid) async {
    final db = await database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'entries',
      {'is_deleted': 1, 'updated_at': now},
      where: 'uuid = ?',
      whereArgs: [uuid],
    );
  }

  /// Restore from recycle bin
  Future<void> restoreEntry(String uuid) async {
    final db = await database;
    await db.update(
      'entries',
      {'is_deleted': 0},
      where: 'uuid = ?',
      whereArgs: [uuid],
    );
  }

  /// Permanently delete
  Future<void> hardDeleteEntry(String uuid) async {
    final db = await database;
    await db.delete('entries', where: 'uuid = ?', whereArgs: [uuid]);
  }

  // ─────────────────────────────────────────────────────────────────
  // UUID-based Merge (the core sync logic)
  // ─────────────────────────────────────────────────────────────────

  /// Merge a remote entry into the local database.
  /// - If UUID doesn't exist locally → INSERT
  /// - If UUID exists → UPDATE only if remote updated_at is NEWER
  Future<void> mergeEntry({
    required String uuid,
    required String service,
    required Uint8List blob,
    required String? remoteUpdatedAt,
    required String category,
    required bool isFavorite,
    required bool isDeleted,
  }) async {
    final db = await database;

    final existing = await db.query(
      'entries',
      columns: ['id', 'updated_at'],
      where: 'uuid = ?',
      whereArgs: [uuid],
    );

    if (existing.isEmpty) {
      // New entry from remote — insert it
      await db.insert('entries', {
        'uuid': uuid,
        'service': service,
        'data': blob,
        'updated_at': remoteUpdatedAt,
        'is_deleted': isDeleted ? 1 : 0,
        'category': category,
        'is_favorite': isFavorite ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      // Entry exists — update only if remote is newer
      final localUpdatedAt = existing.first['updated_at'] as String? ?? '';
      final remoteAt = remoteUpdatedAt ?? '';
      if (remoteAt.compareTo(localUpdatedAt) > 0) {
        await db.update(
          'entries',
          {
            'service': service,
            'data': blob,
            'updated_at': remoteUpdatedAt,
            'is_deleted': isDeleted ? 1 : 0,
            'category': category,
            'is_favorite': isFavorite ? 1 : 0,
          },
          where: 'uuid = ?',
          whereArgs: [uuid],
        );
      }
    }
  }

  /// Close database
  Future<void> close() async {
    final db = _db;
    if (db != null) {
      await db.close();
      _db = null;
    }
  }
}
