// lib/screens/login_screen.dart
// First-time setup + returning user login

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/auth_service.dart';
import '../services/vault_service.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscure = true;
  bool _isFirstTime = false;
  String? _errorMessage;
  Uint8List? _pickedVaultBytes;
  String? _pickedFileName;

  @override
  void initState() {
    super.initState();
    _checkSetup();
  }

  Future<void> _checkSetup() async {
    final setup = await AuthService.instance.isSetupComplete();
    if (mounted) setState(() => _isFirstTime = !setup);
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  // ── Pick .vault file ──────────────────────────────────────────────

  Future<void> _pickVaultFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;

    setState(() {
      _pickedVaultBytes = file.bytes;
      _pickedFileName = file.name;
      _errorMessage = null;
    });
  }

  // ── Login / Setup ─────────────────────────────────────────────────

  Future<void> _submit() async {
    final password = _passwordController.text.trim();
    if (password.isEmpty) {
      setState(() => _errorMessage = 'Please enter your master password.');
      return;
    }

    setState(() { _isLoading = true; _errorMessage = null; });

    try {
      bool success = false;

      if (_isFirstTime) {
        if (_pickedVaultBytes == null) {
          setState(() {
            _errorMessage = 'Please select your .vault backup file first.';
            _isLoading = false;
          });
          return;
        }
        success = await AuthService.instance.setupFromVaultFile(
          _pickedVaultBytes!,
          password,
        );
        if (success) {
          // Merge the vault file into local DB
          await VaultService.importAndMerge(_pickedVaultBytes!, password);
        }
        if (!success && mounted) {
          setState(() => _errorMessage = 'Wrong password or invalid vault file.');
        }
      } else {
        success = await AuthService.instance.login(password);
        if (!success && mounted) {
          setState(() => _errorMessage = 'Wrong master password. Try again.');
        }
      }

      if (success && mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (_, __, ___) => const HomeScreen(),
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
            transitionDuration: const Duration(milliseconds: 400),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              _buildLogo(),
              const SizedBox(height: 48),
              _buildTitle(),
              const SizedBox(height: 32),
              if (_isFirstTime) ...[
                _buildVaultFilePicker(),
                const SizedBox(height: 20),
              ],
              _buildPasswordField(),
              const SizedBox(height: 12),
              if (_errorMessage != null) _buildError(),
              const SizedBox(height: 28),
              _buildSubmitButton(),
              if (_isFirstTime) ...[
                const SizedBox(height: 20),
                _buildOrDivider(),
                const SizedBox(height: 20),
                _buildImportFromDriveButton(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppTheme.primary, AppTheme.accent],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(Icons.lock_rounded, color: Colors.white, size: 28),
        ),
        const SizedBox(width: 14),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Password', style: TextStyle(color: AppTheme.textPrimary, fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
            Text('Vault', style: TextStyle(color: AppTheme.primary, fontSize: 20, fontWeight: FontWeight.w700, height: 1.1)),
          ],
        ),
      ],
    ).animate().fadeIn(duration: 500.ms).slideY(begin: -0.2, end: 0);
  }

  Widget _buildTitle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _isFirstTime ? 'Welcome!' : 'Welcome back!',
          style: const TextStyle(color: AppTheme.textPrimary, fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -0.5),
        ),
        const SizedBox(height: 8),
        Text(
          _isFirstTime
              ? 'Import your vault file to get started.'
              : 'Enter your master password to unlock.',
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 16),
        ),
      ],
    ).animate().fadeIn(delay: 200.ms, duration: 500.ms).slideY(begin: 0.2, end: 0);
  }

  Widget _buildVaultFilePicker() {
    return GestureDetector(
      onTap: _pickVaultFile,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _pickedFileName != null ? AppTheme.success : AppTheme.surfaceBorder,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _pickedFileName != null
                    ? AppTheme.success.withOpacity(0.15)
                    : AppTheme.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _pickedFileName != null ? Icons.check_circle_rounded : Icons.file_upload_rounded,
                color: _pickedFileName != null ? AppTheme.success : AppTheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _pickedFileName ?? 'Select vault file',
                    style: TextStyle(
                      color: _pickedFileName != null ? AppTheme.textPrimary : AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  const Text('Password_vault.vault', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 300.ms, duration: 500.ms);
  }

  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordController,
      obscureText: _obscure,
      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 16),
      decoration: InputDecoration(
        labelText: 'Master Password',
        prefixIcon: const Icon(Icons.key_rounded, color: AppTheme.primary),
        suffixIcon: IconButton(
          icon: Icon(_obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: AppTheme.textMuted),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
      onFieldSubmitted: (_) => _submit(),
    ).animate().fadeIn(delay: 400.ms, duration: 500.ms);
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.error.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.error.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppTheme.error, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(_errorMessage!, style: const TextStyle(color: AppTheme.error, fontSize: 13))),
        ],
      ),
    ).animate().shake(duration: 400.ms);
  }

  Widget _buildSubmitButton() {
    return ElevatedButton(
      onPressed: _isLoading ? null : _submit,
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.primary,
        minimumSize: const Size(double.infinity, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: _isLoading
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
          : Text(
              _isFirstTime ? 'Import & Unlock' : 'Unlock Vault',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
    ).animate().fadeIn(delay: 500.ms, duration: 500.ms);
  }

  Widget _buildOrDivider() {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppTheme.surfaceBorder)),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text('or', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
        ),
        const Expanded(child: Divider(color: AppTheme.surfaceBorder)),
      ],
    );
  }

  Widget _buildImportFromDriveButton() {
    return OutlinedButton.icon(
      onPressed: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in to Google Drive from the Sync screen after importing.')),
        );
      },
      icon: const Icon(Icons.cloud_download_rounded, size: 20),
      label: const Text('Import from Google Drive'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.textSecondary,
        side: const BorderSide(color: AppTheme.surfaceBorder),
        minimumSize: const Size(double.infinity, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
