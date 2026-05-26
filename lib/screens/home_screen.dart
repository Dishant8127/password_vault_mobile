import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/vault_entry.dart';
import '../services/auth_service.dart';
import '../services/database_service.dart';
import '../theme/app_theme.dart';
import '../widgets/password_card.dart';
import 'add_edit_screen.dart';
import 'login_screen.dart';
import 'sync_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<VaultEntry> _allEntries = [];
  List<VaultEntry> _filtered = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  final _searchController = TextEditingController();

  final List<String> _categories = [
    'All', 'Personal', 'Work', 'Finance', 'Social Media',
    'Shopping', 'Entertainment', 'Education', 'Other'
  ];

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────────────

  Future<void> _loadEntries() async {
    setState(() => _isLoading = true);
    final key = AuthService.instance.fernetKey;
    if (key == null) return;

    final entries = await DatabaseService.instance.fetchAllEntries(key);
    if (mounted) {
      setState(() {
        _allEntries = entries;
        _isLoading = false;
        _applyFilters();
      });
    }
  }

  void _applyFilters() {
    var filtered = _allEntries.where((e) => !e.isDeleted).toList();

    if (_selectedCategory != 'All') {
      filtered = filtered.where((e) => e.category == _selectedCategory).toList();
    }

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      filtered = filtered.where((e) =>
        e.service.toLowerCase().contains(q) ||
        e.username.toLowerCase().contains(q)
      ).toList();
    }

    _filtered = filtered;
  }

  // ── Actions ───────────────────────────────────────────────────────

  Future<void> _openAddEntry() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddEditScreen()),
    );
    if (result == true) _loadEntries();
  }

  Future<void> _openEditEntry(VaultEntry entry) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddEditScreen(entry: entry)),
    );
    if (result == true) _loadEntries();
  }

  Future<void> _deleteEntry(VaultEntry entry) async {
    await DatabaseService.instance.softDeleteEntry(entry.uuid);
    _loadEntries();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${entry.service} moved to recycle bin'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await DatabaseService.instance.restoreEntry(entry.uuid);
              _loadEntries();
            },
          ),
        ),
      );
    }
  }

  void _copyPassword(VaultEntry entry) {
    Clipboard.setData(ClipboardData(text: entry.password));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: AppTheme.success, size: 18),
          const SizedBox(width: 10),
          Text('Password copied for ${entry.service}'),
        ]),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _lock() {
    AuthService.instance.lock();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  // ── UI ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSearchBar(),
            _buildCategoryChips(),
            Expanded(child: _buildPasswordList()),
          ],
        ),
      ),
      floatingActionButton: _buildFAB(),
    );
  }

  Widget _buildHeader() {
    final count = _filtered.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Row(
        children: [
          // Logo
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primary, AppTheme.accent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.lock_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Password Vault', style: TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                Text('$count password${count == 1 ? '' : 's'}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              ],
            ),
          ),
          // Sync button
          IconButton(
            icon: const Icon(Icons.sync_rounded, color: AppTheme.accent),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const SyncScreen()));
              _loadEntries();
            },
            tooltip: 'Sync',
          ),
          // Lock button
          IconButton(
            icon: const Icon(Icons.lock_outline_rounded, color: AppTheme.textSecondary),
            onPressed: _lock,
            tooltip: 'Lock',
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms);
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: TextField(
        controller: _searchController,
        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          hintText: 'Search passwords...',
          prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textMuted, size: 22),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted, size: 20),
                  onPressed: () {
                    _searchController.clear();
                    setState(() { _searchQuery = ''; _applyFilters(); });
                  },
                )
              : null,
        ),
        onChanged: (q) => setState(() { _searchQuery = q; _applyFilters(); }),
      ),
    ).animate().fadeIn(delay: 100.ms, duration: 400.ms);
  }

  Widget _buildCategoryChips() {
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemCount: _categories.length,
        itemBuilder: (_, i) {
          final cat = _categories[i];
          final selected = cat == _selectedCategory;
          final color = AppTheme.getCategoryColor(cat);
          return GestureDetector(
            onTap: () => setState(() { _selectedCategory = cat; _applyFilters(); }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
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
        },
      ),
    ).animate().fadeIn(delay: 200.ms, duration: 400.ms);
  }

  Widget _buildPasswordList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
    }

    if (_filtered.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      color: AppTheme.primary,
      backgroundColor: AppTheme.surfaceCard,
      onRefresh: _loadEntries,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemCount: _filtered.length,
        itemBuilder: (_, i) {
          final entry = _filtered[i];
          return PasswordCard(
            entry: entry,
            onTap: () => _openEditEntry(entry),
            onCopy: () => _copyPassword(entry),
            onDelete: () => _deleteEntry(entry),
          ).animate().fadeIn(delay: Duration(milliseconds: i * 40), duration: 300.ms)
              .slideY(begin: 0.1, end: 0);
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasSearch = _searchQuery.isNotEmpty || _selectedCategory != 'All';
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppTheme.primary.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_rounded, size: 48, color: AppTheme.primary),
          ),
          const SizedBox(height: 20),
          Text(
            hasSearch ? 'No results found' : 'No passwords yet',
            style: const TextStyle(color: AppTheme.textPrimary, fontSize: 20, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            hasSearch ? 'Try a different search term.' : 'Tap + to add your first password.',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 14),
          ),
        ],
      ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.9, 0.9), end: const Offset(1, 1)),
    );
  }

  Widget _buildFAB() {
    return FloatingActionButton.extended(
      onPressed: _openAddEntry,
      backgroundColor: AppTheme.primary,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.add_rounded),
      label: const Text('Add Password', style: TextStyle(fontWeight: FontWeight.w600)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ).animate().scale(delay: 600.ms, duration: 300.ms);
  }
}
