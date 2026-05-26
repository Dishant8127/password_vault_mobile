// lib/services/auth_service.dart
// Manages master password verification and session state.

import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:crypto/crypto.dart' as dart_crypto;
import 'crypto_service.dart';
import 'database_service.dart';
import 'vault_service.dart';

class AuthService {
  static AuthService? _instance;
  static const _storage = FlutterSecureStorage();
  static const _keyPasswordHash = 'vault_password_hash';

  // In-memory Fernet key (cleared on lock)
  static Uint8List? _fernetKey;
  static Uint8List? _salt;

  AuthService._();

  static AuthService get instance {
    _instance ??= AuthService._();
    return _instance!;
  }

  // ─────────────────────────────────────────────────────────────────

  bool get isUnlocked => _fernetKey != null;
  Uint8List? get fernetKey => _fernetKey;
  Uint8List? get salt => _salt;

  // ─────────────────────────────────────────────────────────────────
  // First-time setup: set master password from vault file
  // ─────────────────────────────────────────────────────────────────

  /// Import vault file and establish the master password.
  /// Called during onboarding.
  Future<bool> setupFromVaultFile(
    Uint8List vaultFileBytes,
    String masterPassword,
  ) async {
    try {
      final result = VaultService.decryptVaultFile(vaultFileBytes, masterPassword);
      _fernetKey = result.fernetKey;
      _salt = result.salt;

      // Save hashed password for future login verification
      final hash = _hashPassword(masterPassword, result.salt);
      await _storage.write(key: _keyPasswordHash, value: hash);

      // Save salt to local DB
      await DatabaseService.instance.saveSalt(result.salt);

      return true;
    } catch (_) {
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Login with master password
  // ─────────────────────────────────────────────────────────────────

  /// Attempt login using the stored salt + provided password.
  Future<bool> login(String masterPassword) async {
    try {
      final salt = await DatabaseService.instance.loadSalt();
      if (salt == null) return false;

      // Verify via stored hash
      final storedHash = await _storage.read(key: _keyPasswordHash);
      if (storedHash != null) {
        final hash = _hashPassword(masterPassword, salt);
        if (hash != storedHash) return false;
      }

      // Derive fernet key and store in memory
      _fernetKey = CryptoService.deriveKey(masterPassword, salt);
      _salt = salt;
      return true;
    } catch (_) {
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Lock / logout
  // ─────────────────────────────────────────────────────────────────

  void lock() {
    _fernetKey = null;
    _salt = null;
  }

  // ─────────────────────────────────────────────────────────────────
  // Check if first-time setup needed
  // ─────────────────────────────────────────────────────────────────

  Future<bool> isSetupComplete() async {
    final salt = await DatabaseService.instance.loadSalt();
    return salt != null;
  }

  // ─────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────

  String _hashPassword(String password, Uint8List salt) {
    final key = CryptoService.deriveKey(password, salt);
    // Hash the derived key as a simple verifier (not the key itself)
    final hash = dart_crypto.sha256.convert(key).toString();
    return hash;
  }
}
