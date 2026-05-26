// lib/screens/add_edit_screen.dart
// Add a new password or edit an existing one.

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:uuid/uuid.dart';
import '../models/vault_entry.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';

class AddEditScreen extends StatefulWidget {
  final VaultEntry? entry;

  const AddEditScreen({super.key, this.entry});

  @override
  State<AddEditScreen> createState() => _AddEditScreenState();
}

class _AddEditScreenState extends State<AddEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _serviceCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();

  String _category = 'Personal';
  bool _isFavorite = false;
  bool _obscurePassword = true;
  bool _isSaving = false;

  bool get _isEditing => widget.entry != null;

  final List<String> _categories = [
    'Personal', 'Work', 'Finance', 'Social Media',
    'Shopping', 'Entertainment', 'Education', 'Other'
  ];

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final e = widget.entry!;
      _serviceCtrl.text = e.service;
      _usernameCtrl.text = e.username;
      _passwordCtrl.text = e.password;
      _notesCtrl.text = e.notes ?? '';
      _urlCtrl.text = e.url ?? '';
      _category = e.category == 'All' ? 'Personal' : e.category;
      _isFavorite = e.isFavorite;
    }
  }

  @override
  void dispose() {
    _serviceCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _notesCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  // ── Save ──────────────────────────────────────────────────────────

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final key = AuthService.instance.fernetKey;
    if (key == null) return;

    final now = DateTime.now().toUtc();
    final entry = VaultEntry(
      id: widget.entry?.id,
      uuid: widget.entry?.uuid ?? const Uuid().v4(),
      service: _serviceCtrl.text.trim(),
      username: _usernameCtrl.text.trim(),
      password: _passwordCtrl.text,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      url: _urlCtrl.text.trim().isEmpty ? null : _urlCtrl.text.trim(),
      category: _category,
      isFavorite: _isFavorite,
      updatedAt: now,
    );

    try {
      if (_isEditing) {
        await DatabaseService.instance.updateEntry(key, entry);
      } else {
        await DatabaseService.instance.addEntry(key, entry);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Password' : 'New Password'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context, false),
        ),
        actions: [
          IconButton(
            icon: Icon(
              _isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: _isFavorite ? AppTheme.warning : AppTheme.textMuted,
            ),
            onPressed: () => setState(() => _isFavorite = !_isFavorite),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildServiceIcon(),
            const SizedBox(height: 24),
            _buildField(
              controller: _serviceCtrl,
              label: 'Service / App name',
              icon: Icons.apps_rounded,
              validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
            ),
            const SizedBox(height: 14),
            _buildField(
              controller: _usernameCtrl,
              label: 'Username / Email',
              icon: Icons.person_rounded,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 14),
            _buildPasswordField(),
            const SizedBox(height: 14),
            _buildField(
              controller: _urlCtrl,
              label: 'Website URL (optional)',
              icon: Icons.link_rounded,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 14),
            _buildField(
              controller: _notesCtrl,
              label: 'Notes (optional)',
              icon: Icons.notes_rounded,
              maxLines: 3,
            ),
            const SizedBox(height: 20),
            _buildCategorySelector(),
            const SizedBox(height: 28),
            _buildSaveButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceIcon() {
    final color = AppTheme.getCategoryColor(_category);
    final initial = _serviceCtrl.text.isNotEmpty
        ? _serviceCtrl.text[0].toUpperCase()
        : '+';
    return Center(
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withOpacity(0.6)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Center(
          child: Text(
            initial,
            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    ).animate().scale(duration: 400.ms, curve: Curves.elasticOut);
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.primary, size: 20),
      ),
      validator: validator,
      onChanged: (_) { if (label.contains('Service')) setState(() {}); },
    );
  }

  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordCtrl,
      obscureText: _obscurePassword,
      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 15, fontFamily: 'monospace'),
      decoration: InputDecoration(
        labelText: 'Password',
        prefixIcon: const Icon(Icons.key_rounded, color: AppTheme.primary, size: 20),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Generate password
            IconButton(
              icon: const Icon(Icons.auto_awesome_rounded, size: 20, color: AppTheme.accent),
              tooltip: 'Generate password',
              onPressed: () {
                final generated = _generatePassword();
                _passwordCtrl.text = generated;
                setState(() => _obscurePassword = false);
              },
            ),
            // Toggle visibility
            IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                size: 20,
                color: AppTheme.textMuted,
              ),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Category', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w500)),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _categories.map((cat) {
            final selected = cat == _category;
            final color = AppTheme.getCategoryColor(cat);
            return GestureDetector(
              onTap: () => setState(() => _category = cat),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: selected ? color.withOpacity(0.2) : AppTheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: selected ? color : AppTheme.surfaceBorder,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Text(
                  cat,
                  style: TextStyle(
                    color: selected ? color : AppTheme.textMuted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    fontSize: 13,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSaveButton() {
    return ElevatedButton(
      onPressed: _isSaving ? null : _save,
      child: _isSaving
          ? const SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
            )
          : Text(_isEditing ? 'Save Changes' : 'Add Password'),
    );
  }

  String _generatePassword() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#\$%^&*()_+-=[]{}';
    final buffer = StringBuffer();
    for (var i = 0; i < 16; i++) {
      buffer.write(chars[DateTime.now().microsecond % chars.length + i % chars.length >= chars.length
          ? (DateTime.now().microsecond % chars.length + i % chars.length) % chars.length
          : DateTime.now().microsecond % chars.length]);
    }
    // Better randomness
    const upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    const lower = 'abcdefghijklmnopqrstuvwxyz';
    const digits = '0123456789';
    const special = '!@#\$%^&*';
    const all = upper + lower + digits + special;
    final now = DateTime.now().microsecondsSinceEpoch;
    final result = List.generate(16, (i) => all[(now * (i + 1) * 31337) % all.length]);
    return result.join();
  }
}
