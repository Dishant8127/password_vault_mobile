// lib/services/crypto_service.dart
//
// Dart implementation of Python's Fernet + PBKDF2 encryption.
// Compatible with the desktop app's core/crypto.py:
//   - Key derivation: PBKDF2-HMAC-SHA256, 200,000 iterations, 32-byte key
//   - Encryption: Fernet (AES-128-CBC + HMAC-SHA256)
//   - Fernet key format: URL-safe base64(32 bytes) → split: 16B HMAC key + 16B AES key
//
// Fernet token layout (after base64url decode):
//   Byte 0      : version (0x80)
//   Bytes 1-8   : timestamp (big-endian uint64)
//   Bytes 9-24  : IV (16 bytes)
//   Bytes 25..N-32 : ciphertext (AES-128-CBC, PKCS7)
//   Bytes N-32..N  : HMAC-SHA256 (32 bytes) over everything before it

import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart' as dart_crypto;
import 'package:pointycastle/export.dart';

class CryptoService {
  // KDF iterations — must match desktop: KDF_ITERATIONS = 200_000
  static const int _kdfIterations = 200000;

  // ─────────────────────────────────────────────────────────────────
  // Key Derivation
  // ─────────────────────────────────────────────────────────────────

  /// Derive a 32-byte key from [password] + [salt] using PBKDF2-HMAC-SHA256.
  /// Returns the URL-safe base64 encoded key (the "Fernet key").
  static Uint8List deriveKey(String password, Uint8List salt) {
    final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    pbkdf2.init(Pbkdf2Parameters(salt, _kdfIterations, 32));
    final passwordBytes = Uint8List.fromList(utf8.encode(password));
    final keyBytes = pbkdf2.process(passwordBytes);
    return keyBytes;
  }

  /// Derive key and return as URL-safe base64 (matches Python's base64.urlsafe_b64encode)
  static String deriveFernetKey(String password, Uint8List salt) {
    final keyBytes = deriveKey(password, salt);
    return base64Url.encode(keyBytes);
  }

  // ─────────────────────────────────────────────────────────────────
  // Fernet Decryption
  // ─────────────────────────────────────────────────────────────────

  /// Decrypt a Fernet token (bytes) using a 32-byte raw key.
  /// Returns the plaintext bytes, or throws on failure.
  static Uint8List fernetDecrypt(Uint8List fernetKeyBytes, Uint8List token) {
    // Fernet signing key = first 16 bytes, encryption key = last 16 bytes
    final signingKey = fernetKeyBytes.sublist(0, 16);
    final encryptionKey = fernetKeyBytes.sublist(16, 32);

    // Verify HMAC: covers everything except last 32 bytes
    final message = token.sublist(0, token.length - 32);
    final expectedHmac = token.sublist(token.length - 32);

    final hmac = dart_crypto.Hmac(dart_crypto.sha256, signingKey);
    final actualHmac = hmac.convert(message).bytes;

    if (!_constantTimeEqual(actualHmac, expectedHmac)) {
      throw Exception('Fernet HMAC verification failed — wrong master password or corrupted data.');
    }

    // Extract IV (bytes 9-24) and ciphertext (bytes 25 to len-32)
    final iv = token.sublist(9, 25);
    final ciphertext = token.sublist(25, token.length - 32);

    // AES-128-CBC decrypt with PKCS7 unpadding
    final cipher = CBCBlockCipher(AESEngine());
    cipher.init(false, ParametersWithIV(KeyParameter(encryptionKey), iv));

    final plaintext = Uint8List(ciphertext.length);
    for (var offset = 0; offset < ciphertext.length; offset += 16) {
      cipher.processBlock(ciphertext, offset, plaintext, offset);
    }

    // Remove PKCS7 padding
    final padLen = plaintext.last;
    if (padLen < 1 || padLen > 16) {
      throw Exception('Invalid PKCS7 padding.');
    }
    return plaintext.sublist(0, plaintext.length - padLen);
  }

  /// Encrypt plaintext bytes using Fernet with a 32-byte raw key.
  /// Returns Fernet token as bytes.
  static Uint8List fernetEncrypt(Uint8List fernetKeyBytes, Uint8List plaintext) {
    final signingKey = fernetKeyBytes.sublist(0, 16);
    final encryptionKey = fernetKeyBytes.sublist(16, 32);

    // Generate IV
    final random = FortunaRandom();
    random.seed(KeyParameter(
      Uint8List.fromList(DateTime.now().millisecondsSinceEpoch.toString().codeUnits),
    ));
    final iv = Uint8List(16);
    for (var i = 0; i < 16; i++) iv[i] = random.nextUint8();

    // PKCS7 padding
    final padLen = 16 - (plaintext.length % 16);
    final padded = Uint8List(plaintext.length + padLen);
    padded.setAll(0, plaintext);
    padded.fillRange(plaintext.length, padded.length, padLen);

    // AES-128-CBC encrypt
    final cipher = CBCBlockCipher(AESEngine());
    cipher.init(true, ParametersWithIV(KeyParameter(encryptionKey), iv));
    final ciphertext = Uint8List(padded.length);
    for (var offset = 0; offset < padded.length; offset += 16) {
      cipher.processBlock(padded, offset, ciphertext, offset);
    }

    // Fernet token: version(1) + timestamp(8) + iv(16) + ciphertext + hmac(32)
    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final tokenWithoutHmac = BytesBuilder()
      ..addByte(0x80)
      ..add(_uint64BigEndian(timestamp))
      ..add(iv)
      ..add(ciphertext);
    final tokenBytes = tokenWithoutHmac.toBytes();

    final hmac = dart_crypto.Hmac(dart_crypto.sha256, signingKey);
    final hmacBytes = hmac.convert(tokenBytes).bytes;

    final fullToken = Uint8List(tokenBytes.length + 32);
    fullToken.setAll(0, tokenBytes);
    fullToken.setAll(tokenBytes.length, hmacBytes);

    return fullToken;
  }

  // ─────────────────────────────────────────────────────────────────
  // High-level: decrypt a blob (base64url Fernet token) → JSON map
  // ─────────────────────────────────────────────────────────────────

  /// Decrypt a single vault entry blob (bytes from DB / backup).
  /// [fernetKeyBytes] = 32 raw bytes from [deriveKey].
  static Map<String, dynamic> decryptEntry(
    Uint8List fernetKeyBytes,
    Uint8List blob,
  ) {
    // blob is a URL-safe base64 encoded Fernet token
    final token = base64Url.decode(base64Url.normalize(String.fromCharCodes(blob)));
    final plaintext = fernetDecrypt(fernetKeyBytes, token);
    final json = utf8.decode(plaintext);
    return jsonDecode(json) as Map<String, dynamic>;
  }

  /// Encrypt a JSON payload → blob bytes (URL-safe base64 Fernet token).
  static Uint8List encryptEntry(
    Uint8List fernetKeyBytes,
    Map<String, dynamic> payload,
  ) {
    // Sort keys for consistency with Python's sort_keys=True
    final sortedPayload = Map.fromEntries(
      payload.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
    );
    final json = jsonEncode(sortedPayload);
    final plaintext = Uint8List.fromList(utf8.encode(json));
    final token = fernetEncrypt(fernetKeyBytes, plaintext);
    return Uint8List.fromList(base64Url.encode(token).codeUnits);
  }

  // ─────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────

  static bool _constantTimeEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a[i] ^ b[i];
    }
    return result == 0;
  }

  static Uint8List _uint64BigEndian(int value) {
    final bytes = Uint8List(8);
    for (var i = 7; i >= 0; i--) {
      bytes[i] = value & 0xFF;
      value >>= 8;
    }
    return bytes;
  }
}
