// lib/models/vault_entry.dart
// Represents a single password entry in the vault
class VaultEntry {
  final int? id;
  final String uuid;
  final String service;
  final String username;
  final String password;
  final String? notes;
  final String? url;
  final String category;
  final bool isFavorite;
  final bool isDeleted;
  final DateTime? updatedAt;

  const VaultEntry({
    this.id,
    required this.uuid,
    required this.service,
    required this.username,
    required this.password,
    this.notes,
    this.url,
    this.category = 'All',
    this.isFavorite = false,
    this.isDeleted = false,
    this.updatedAt,
  });

  // Create from decrypted JSON payload (from .vault file)
  factory VaultEntry.fromPayload(Map<String, dynamic> payload, {
    int? id,
    required String uuid,
    bool isDeleted = false,
    DateTime? updatedAt,
  }) {
    return VaultEntry(
      id: id,
      uuid: uuid,
      service: payload['service'] ?? '',
      username: payload['login'] ?? payload['username'] ?? '',
      password: payload['password'] ?? '',
      notes: payload['notes'],
      url: payload['url'],
      category: payload['category'] ?? 'All',
      isFavorite: payload['favorite'] == true,
      isDeleted: isDeleted,
      updatedAt: updatedAt,
    );
  }

  // Convert to payload for encryption
  Map<String, dynamic> toPayload() {
    return {
      'service': service,
      'login': username,
      'password': password,
      'notes': notes ?? '',
      'url': url ?? '',
      'category': category,
      'favorite': isFavorite,
      'updated_at': (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'uuid': uuid,
    };
  }

  VaultEntry copyWith({
    int? id,
    String? uuid,
    String? service,
    String? username,
    String? password,
    String? notes,
    String? url,
    String? category,
    bool? isFavorite,
    bool? isDeleted,
    DateTime? updatedAt,
  }) {
    return VaultEntry(
      id: id ?? this.id,
      uuid: uuid ?? this.uuid,
      service: service ?? this.service,
      username: username ?? this.username,
      password: password ?? this.password,
      notes: notes ?? this.notes,
      url: url ?? this.url,
      category: category ?? this.category,
      isFavorite: isFavorite ?? this.isFavorite,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
