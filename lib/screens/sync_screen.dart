// lib/screens/sync_screen.dart
// Sync vault with Google Drive — upload and download.

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/auth_service.dart';
import '../services/sync_service.dart';
import '../services/vault_service.dart';
import '../theme/app_theme.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  bool _isSyncing = false;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _isSignedIn = false;

  @override
  void initState() {
    super.initState();
    setState(() => _isSignedIn = SyncService.isSignedIn);
  }

  void _showStatus(String msg, {bool isError = false}) {
    setState(() {
      _statusMessage = msg;
      _statusIsError = isError;
      _isSyncing = false;
    });
  }

  // ── Google Drive ──────────────────────────────────────────────────

  Future<void> _signIn() async {
    setState(() { _isSyncing = true; _statusMessage = null; });
    final success = await SyncService.signIn();
    setState(() {
      _isSignedIn = success;
      _isSyncing = false;
    });
    _showStatus(
      success ? 'Signed in to Google Drive ✓' : 'Sign-in failed.',
      isError: !success,
    );
  }

  Future<void> _signOut() async {
    await SyncService.signOut();
    setState(() => _isSignedIn = false);
  }

  Future<void> _uploadToDrive() async {
    setState(() { _isSyncing = true; _statusMessage = null; });
    final msg = await SyncService.uploadToDrive();
    _showStatus(msg, isError: msg.contains('failed') || msg.contains('Not'));
  }

  Future<void> _downloadFromDrive() async {
    // Need master password to decrypt remote file before merging
    final password = await _askForPassword();
    if (password == null) return;

    setState(() { _isSyncing = true; _statusMessage = null; });
    final msg = await SyncService.downloadAndMerge(password);
    _showStatus(msg, isError: msg.contains('failed') || msg.contains('Not'));
  }

  // ── Manual file import ────────────────────────────────────────────

  Future<void> _importFromFile() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
    if (result == null || result.files.isEmpty) return;

    final file = result.files.first;
    if (file.bytes == null) return;

    final password = await _askForPassword();
    if (password == null) return;

    setState(() { _isSyncing = true; _statusMessage = null; });
    try {
      final count = await VaultService.importAndMerge(file.bytes!, password);
      _showStatus('Imported $count entries from ${file.name} ✓');
    } catch (e) {
      _showStatus('Import failed: $e', isError: true);
    }
  }

  Future<void> _exportToFile() async {
    final fernetKey = AuthService.instance.fernetKey;
    final salt = AuthService.instance.salt;
    if (fernetKey == null || salt == null) {
      _showStatus('Not logged in.', isError: true);
      return;
    }

    setState(() { _isSyncing = true; _statusMessage = null; });
    try {
      final bytes = await VaultService.exportVaultFile(fernetKey, salt);
      // Save to downloads via share
      _showStatus('Export ready (${bytes.length} bytes). Use Share to save.');
      setState(() => _isSyncing = false);
    } catch (e) {
      _showStatus('Export failed: $e', isError: true);
    }
  }

  Future<String?> _askForPassword() async {
    final ctrl = TextEditingController();
    bool obscure = true;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppTheme.surfaceCard,
          title: const Text('Enter Master Password', style: TextStyle(color: AppTheme.textPrimary)),
          content: TextField(
            controller: ctrl,
            obscureText: obscure,
            autofocus: true,
            style: const TextStyle(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: 'Master password',
              suffixIcon: IconButton(
                icon: Icon(obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    color: AppTheme.textMuted),
                onPressed: () => setS(() => obscure = !obscure),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              style: ElevatedButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10)),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
  }

  // ── UI ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Sync & Backup')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildStatusCard(),
          const SizedBox(height: 20),
          _buildGDriveSection(),
          const SizedBox(height: 24),
          _buildDividerLabel('Manual File Sync'),
          const SizedBox(height: 16),
          _buildManualSection(),
          const SizedBox(height: 24),
          _buildInfoCard(),
        ],
      ),
    );
  }

  Widget _buildStatusCard() {
    if (_statusMessage == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _statusIsError
            ? AppTheme.error.withOpacity(0.1)
            : AppTheme.success.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _statusIsError
              ? AppTheme.error.withOpacity(0.3)
              : AppTheme.success.withOpacity(0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            _statusIsError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            color: _statusIsError ? AppTheme.error : AppTheme.success,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _statusMessage!,
              style: TextStyle(
                color: _statusIsError ? AppTheme.error : AppTheme.success,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: -0.2, end: 0);
  }

  Widget _buildGDriveSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle('Google Drive', Icons.cloud_rounded, AppTheme.accent),
        const SizedBox(height: 14),
        // Account tile
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surfaceCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.surfaceBorder),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isSignedIn
                      ? AppTheme.success.withOpacity(0.1)
                      : AppTheme.textMuted.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_circle_rounded,
                  color: _isSignedIn ? AppTheme.success : AppTheme.textMuted,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isSignedIn
                          ? SyncService.userEmail ?? 'Signed in'
                          : 'Not connected',
                      style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      _isSignedIn ? 'Google Drive connected' : 'Tap to sign in',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (_isSignedIn)
                TextButton(
                  onPressed: _signOut,
                  child: const Text('Sign out', style: TextStyle(color: AppTheme.error, fontSize: 13)),
                )
              else
                ElevatedButton(
                  onPressed: _isSyncing ? null : _signIn,
                  style: ElevatedButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: const Text('Sign in', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
        ),
        if (_isSignedIn) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildActionButton(
                  icon: Icons.cloud_upload_rounded,
                  label: 'Upload to Drive',
                  color: AppTheme.primary,
                  onTap: _isSyncing ? null : _uploadToDrive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildActionButton(
                  icon: Icons.cloud_download_rounded,
                  label: 'Download & Merge',
                  color: AppTheme.accent,
                  onTap: _isSyncing ? null : _downloadFromDrive,
                ),
              ),
            ],
          ),
        ],
      ],
    ).animate().fadeIn(delay: 100.ms, duration: 400.ms);
  }

  Widget _buildManualSection() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.file_upload_rounded,
                label: 'Import .vault file',
                color: AppTheme.warning,
                onTap: _isSyncing ? null : _importFromFile,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionButton(
                icon: Icons.file_download_rounded,
                label: 'Export .vault file',
                color: AppTheme.success,
                onTap: _isSyncing ? null : _exportToFile,
              ),
            ),
          ],
        ),
      ],
    ).animate().fadeIn(delay: 200.ms, duration: 400.ms);
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.5 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withOpacity(0.3)),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.primary.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppTheme.primary, size: 18),
              SizedBox(width: 8),
              Text('How sync works', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            '• Each password has a unique ID (UUID)\n'
            '• Download merges new/updated passwords — never deletes existing ones\n'
            '• Upload sends your local vault to Google Drive\n'
            '• Laptop app auto-reads the file from OneDrive/Drive folder',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.6),
          ),
        ],
      ),
    ).animate().fadeIn(delay: 300.ms, duration: 400.ms);
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Text(title, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _buildDividerLabel(String label) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppTheme.surfaceBorder)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        ),
        const Expanded(child: Divider(color: AppTheme.surfaceBorder)),
      ],
    );
  }
}
