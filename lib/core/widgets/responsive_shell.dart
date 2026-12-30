import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod;
import 'package:provider/provider.dart';
import '../api/api_client.dart';
import '../api/api_config.dart';
import '../models/user_model.dart';
import '../providers/app_providers.dart';
import '../providers/auth_provider.dart';
import '../models/notification_model.dart';
import '../providers/bit_tool_reload_coordinator.dart';
import '../providers/notification_provider.dart';
import 'user_avatar.dart';
import '../../features/calculator/calculator_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/notes/notes_screen.dart';
import '../../features/contacts/contacts_screen.dart';
import '../../features/keyboard/keyboard_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/support/help_support_screen.dart';
import '../../features/legal/legal_document_screen.dart';
import '../../features/auth/sign_in_screen.dart';
import '../../features/manage_account/core/network/token_service.dart';
import '../../features/manage_account/data/providers/account_provider.dart';
import '../../features/manage_account/presentation/manage_account_screen.dart';
import '../../features/storage/data/providers/storage_provider.dart';
import '../auth/auth_storage.dart';

class _SearchResultItem {
  final String title;
  final String subtitle;
  final String category;
  final IconData icon;
  final Color iconColor;
  final List<String> keywords;
  final VoidCallback onTap;

  _SearchResultItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.iconColor,
    this.keywords = const [],
    required this.onTap,
  });
}

class ResponsiveShell extends StatefulWidget {
  const ResponsiveShell({super.key});

  @override
  State<ResponsiveShell> createState() => _ResponsiveShellState();
}

class _ResponsiveShellState extends State<ResponsiveShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;
  int _previousIndex = 0;
  int _mobileNavTab = 0; // 0 = Home, 1 = Profile
  bool _mobileToolOpened = false;
  bool _isSwitchAccountExpanded = false;
  Future<List<Map<String, dynamic>>>? _savedAccountsFuture;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final LayerLink _searchLayerLink = LayerLink();
  final ValueNotifier<int> _calcMobileTabNotifier = ValueNotifier<int>(0);
  final BitToolReloadCoordinator _reloadCoordinator = BitToolReloadCoordinator();
  OverlayEntry? _searchOverlayEntry;

  final List<String> _titles = [
    'Calculator',
    'Calendar',
    'Notes',
    'Contacts',
    'Keyboard',
  ];

  final List<IconData> _icons = [
    Icons.calculate_outlined,
    Icons.calendar_today_outlined,
    Icons.description_outlined,
    Icons.people_outline_rounded,
    Icons.keyboard_outlined,
  ];

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _savedAccountsFuture = _loadSavedAccountsWithAvatars();
  }

  void _refreshSavedAccounts() {
    if (!mounted) return;
    setState(() {
      _savedAccountsFuture = _loadSavedAccountsWithAvatars();
    });
  }

  final Set<String> _avatarFetchAttemptedEmails = <String>{};
  final ApiClient _avatarApiClient = ApiClient();
  List<Map<String, dynamic>> _cachedSavedAccounts = const [];

  Future<List<Map<String, dynamic>>> _loadSavedAccountsWithAvatars() async {
    final accounts = await TokenService.getSavedAccountsFromRegistry();

    final futures = accounts.map((acc) async {
      final email = (acc['email']?.toString() ?? '').trim().toLowerCase();
      var avatarUrl = (acc['avatarUrl']?.toString() ?? '').trim();

      if (avatarUrl.isEmpty && email.isNotEmpty) {
        final cached = (await TokenService.getUserAvatar(email) ?? '').trim();
        if (cached.isNotEmpty) {
          avatarUrl = cached;
        }
      }

      if (avatarUrl.isEmpty &&
          email.isNotEmpty &&
          !_avatarFetchAttemptedEmails.contains(email)) {
        final token = (acc['accessToken']?.toString() ?? '').trim();
        if (token.isNotEmpty && token != 'mock_sso_token') {
          _avatarFetchAttemptedEmails.add(email);
          try {
            final raw = await _avatarApiClient
                .get(ApiConfig.currentUserUri, token: token)
                .timeout(const Duration(seconds: 3));
            if (raw is Map<String, dynamic> &&
                raw['success'] == true &&
                raw['data'] is Map<String, dynamic>) {
              final fetchedUser = UserModel.fromJson(
                raw['data'] as Map<String, dynamic>,
              );
              final resolved = fetchedUser.resolvedProfilePictureUrl?.trim() ?? '';
              if (resolved.isNotEmpty) {
                avatarUrl = resolved;
                await TokenService.saveUserAvatar(email, resolved);
              }
            }
          } catch (_) {}
        }
      }

      return {...acc, 'avatarUrl': avatarUrl};
    });

    final result = await Future.wait(futures);
    _cachedSavedAccounts = result;
    return result;
  }

  Future<void> _ensureCurrentAccountInRegistry(AuthProvider? auth) async {
    final user = auth?.user;
    if (user == null || user.email.trim().isEmpty) return;
    try {
      final token = await (auth?.authStorage ?? AuthStorage()).getToken() ??
          await TokenService.getAccessToken();
      if (token != null && token.isNotEmpty) {
        await TokenService.syncWithAuth(
          token: token,
          email: user.email,
          name: user.displayName,
          avatarUrl: user.profilePictureUrl,
        );
      }
    } catch (_) {}
  }

  Future<void> _handleAddAnotherAccount(AuthProvider? auth) async {
    // Persist active account in background so SignInScreen opens on the next frame
    _ensureCurrentAccountInRegistry(auth);
    if (!mounted) return;
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const SignInScreen()),
    );
    if (!mounted) return;
    _refreshSavedAccounts();
    if (added == true) {
      setState(() {
        _isSwitchAccountExpanded = false;
        _mobileNavTab = 0;
        _mobileToolOpened = false;
      });
    }
  }

  Future<void> _switchToSavedAccount(
    Map<String, dynamic> acc,
    AuthProvider? auth,
  ) async {
    final email = (acc['email']?.toString() ?? '').trim().toLowerCase();
    final token = acc['accessToken']?.toString() ?? '';
    final name = acc['name']?.toString() ?? '';
    final avatar = acc['avatarUrl']?.toString() ?? '';
    if (email.isEmpty) return;

    // 1. Update UI immediately and invalidate reload state
    _reloadCoordinator.invalidateForAccountSwitch();
    setState(() {
      _isSwitchAccountExpanded = false;
      _mobileNavTab = 0;
      _mobileToolOpened = false;
      _currentIndex = 0;
    });

    // 2. Single parallel session switch (avoid redundant double keystore writes)
    await TokenService.switchActiveAccountSession(email);
    if (token.isNotEmpty && TokenService.cachedAccessToken != token) {
      final authStorage = auth?.authStorage ?? AuthStorage();
      await authStorage.saveToken(token);
    }

    if (mounted) {
      try {
        final container = riverpod.ProviderScope.containerOf(
          context,
          listen: false,
        );
        await container
            .read(accountsProvider.notifier)
            .switchAccount(email, null, false);
        container.read(storageQuotaProvider.notifier).onAccountSwitched(email);
      } catch (_) {}
    }

    if (auth != null) {
      auth.setAuthenticatedUser(
        UserModel(
          id: 0,
          email: email,
          fullName: name.isNotEmpty ? name : email.split('@').first,
          profilePictureUrl: avatar.isNotEmpty ? avatar : null,
        ),
      );
      auth.refreshUserSilently();
    }

    if (!mounted) return;
    _refreshSavedAccounts();
  }

  Future<void> _signOutCurrentAccountOnly(AuthProvider? auth) async {
    final currentEmail = auth?.user?.email.trim().toLowerCase() ?? '';
    if (currentEmail.isEmpty) {
      await _signOutAllAccounts(auth);
      return;
    }

    // Capture departing account token so background revocation never wipes the next account
    final existing = _cachedSavedAccounts.isNotEmpty
        ? _cachedSavedAccounts
        : await TokenService.getSavedAccountsFromRegistry();
    final departingToken = existing
            .firstWhere(
              (a) =>
                  (a['email']?.toString() ?? '').trim().toLowerCase() ==
                  currentEmail,
              orElse: () => const {},
            )['accessToken']
            ?.toString() ??
        TokenService.cachedAccessToken ??
        '';

    await TokenService.removeAccountFromRegistry(currentEmail);

    final next = existing.where((a) {
      final e = (a['email']?.toString() ?? '').trim().toLowerCase();
      return e.isNotEmpty && e != currentEmail;
    }).toList();
    _cachedSavedAccounts = next;

    if (departingToken.isNotEmpty) {
      _avatarApiClient
          .post(
            ApiConfig.buildAuthUri('/api/auth/logout'),
            token: departingToken,
          )
          .timeout(const Duration(seconds: 2))
          .catchError((_) {});
    }

    if (next.isNotEmpty) {
      await _switchToSavedAccount(next.first, auth);
    } else {
      await _signOutAllAccounts(auth);
    }
  }

  Future<void> _signOutAllAccounts(AuthProvider? auth) async {
    _cachedSavedAccounts = const [];
    _avatarFetchAttemptedEmails.clear();
    if (mounted) {
      try {
        final container = riverpod.ProviderScope.containerOf(
          context,
          listen: false,
        );
        container.read(accountsProvider.notifier).clear();
      } catch (_) {}
    }
    if (auth != null) {
      // auth.signOut() clears both AuthStorage and TokenService.clearAll() once
      await auth.signOut();
    } else {
      await TokenService.clearAll();
    }
  }

  @override
  void dispose() {
    _hideSearchOverlay();
    _searchController.dispose();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _calcMobileTabNotifier.dispose();
    _reloadCoordinator.dispose();
    super.dispose();
  }

  T? _tryReadProvider<T>() {
    try {
      return Provider.of<T>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleFullAppReload() async {
    final authProvider = _tryReadProvider<AuthProvider>();
    final user = authProvider?.user;
    final accountKey = (user?.email.trim().isNotEmpty == true)
        ? user!.email.trim().toLowerCase()
        : (user?.id.toString() ?? 'guest');

    final notificationProvider = _tryReadProvider<NotificationProvider>();
    final calculatorProvider = _tryReadProvider<CalculatorProvider>();
    final calendarProvider = _tryReadProvider<CalendarProvider>();
    final contactsProvider = _tryReadProvider<ContactsProvider>();
    final notesProvider = _tryReadProvider<NotesProvider>();

    final tasks = <String, ReloadTask>{
      if (authProvider != null)
        'auth': () => authProvider.refreshUserSilently(),
      if (notificationProvider != null)
        'notifications': () =>
            notificationProvider.fetchNotifications(forceRefresh: true),
      if (calculatorProvider != null)
        'calculator': () => Future.wait([
              calculatorProvider.fetchHistory(forceRefresh: true),
              calculatorProvider.fetchCompareHistory(forceRefresh: true),
            ]),
      if (calendarProvider != null)
        'calendar': () => calendarProvider.fetchInitialData(forceRefresh: true),
      if (contactsProvider != null)
        'contacts': () => contactsProvider.fetchContacts(forceRefresh: true),
      if (notesProvider != null)
        'notes': () => notesProvider.fetchNotes(forceRefresh: true),
    };

    await _reloadCoordinator.reloadAll(
      accountKey: accountKey,
      moduleTasks: tasks,
      force: true,
    );

    if (mounted) {
      _refreshSavedAccounts();
    }
  }

  Widget _wrapWithBlinkReload({
    required Widget scrollChild,
  }) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return RefreshIndicator.adaptive(
      color: const Color(0xFF2563EB),
      onRefresh: _handleFullAppReload,
      child: AnimatedBuilder(
        animation: _reloadCoordinator,
        builder: (context, child) {
          return AnimatedOpacity(
            opacity: _reloadCoordinator.isBlinking ? 0.72 : 1.0,
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 130),
            curve: Curves.easeOut,
            child: child,
          );
        },
        child: scrollChild,
      ),
    );
  }

  void _onSearchFocusChanged() {
    if (_searchFocusNode.hasFocus) {
      _showSearchOverlay();
    } else {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted && !_searchFocusNode.hasFocus) {
          _hideSearchOverlay();
        }
      });
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _switchTab(int index) {
    _hideSearchOverlay();
    _searchFocusNode.unfocus();
    if (_currentIndex != index && _currentIndex < 5) {
      _previousIndex = _currentIndex;
    }
    setState(() {
      _currentIndex = index;
      if (index < 5) {
        _mobileNavTab = 0;
        _mobileToolOpened = true;
      } else {
        _mobileNavTab = 1;
        _mobileToolOpened = true;
      }
    });
  }

  void _showSearchOverlay() {
    if (!mounted) return;
    if (_searchOverlayEntry != null) return;
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;

    _searchOverlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final isDark = Theme.of(overlayContext).brightness == Brightness.dark;
        return Positioned(
          width: 380,
          child: CompositedTransformFollower(
            link: _searchLayerLink,
            showWhenUnlinked: false,
            offset: const Offset(0, 44),
            child: TapRegion(
              groupId: 'header_search',
              child: Material(
                elevation: 10,
                shadowColor: Colors.black.withValues(alpha: 0.28),
                borderRadius: BorderRadius.circular(16),
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                clipBehavior: Clip.antiAlias,
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 380),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (ctx, value, _) {
                      final results = _getFilteredResults(value.text);
                      return _buildSearchResultsList(
                        results,
                        isDark,
                        value.text,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(_searchOverlayEntry!);
  }

  void _hideSearchOverlay() {
    if (_searchOverlayEntry != null) {
      if (_searchOverlayEntry!.mounted) {
        _searchOverlayEntry!.remove();
      }
      _searchOverlayEntry = null;
    }
  }

  String _formatEventDate(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, $hour:$min $ampm';
  }

  List<_SearchResultItem> _getFilteredResults(String query) {
    final q = query.trim().toLowerCase();
    final List<_SearchResultItem> results = [];

    // 1. Core Tools
    final allTools = [
      _SearchResultItem(
        title: 'Calculator',
        subtitle: 'Math calculations, GST tax, discount & tape history',
        category: 'Tools',
        icon: Icons.calculate_outlined,
        iconColor: const Color(0xFF3B82F6),
        keywords: [
          'calc',
          'calculator',
          'math',
          'gst',
          'tax',
          'discount',
          'tape',
          'history',
          'sum',
          'add',
          'bnx',
          'bnx mail',
          'cliks',
          'cliks business',
          'cross-app',
          'cross app',
        ],
        onTap: () => _switchTab(0),
      ),
      _SearchResultItem(
        title: 'Calendar',
        subtitle: 'Schedule meetings, agendas & events',
        category: 'Tools',
        icon: Icons.calendar_today_outlined,
        iconColor: const Color(0xFF8B5CF6),
        keywords: [
          'calendar',
          'cal',
          'schedule',
          'event',
          'events',
          'meeting',
          'date',
          'agenda',
        ],
        onTap: () => _switchTab(1),
      ),
      _SearchResultItem(
        title: 'Notes',
        subtitle: 'Personal notes, scratchpad & markdown docs',
        category: 'Tools',
        icon: Icons.description_outlined,
        iconColor: const Color(0xFFF59E0B),
        keywords: [
          'notes',
          'note',
          'scratchpad',
          'memo',
          'text',
          'doc',
          'write',
          'todo',
        ],
        onTap: () => _switchTab(2),
      ),
      _SearchResultItem(
        title: 'Contacts',
        subtitle: 'Directory, teammates & client address book',
        category: 'Tools',
        icon: Icons.people_outline_rounded,
        iconColor: const Color(0xFF10B981),
        keywords: [
          'contacts',
          'contact',
          'people',
          'team',
          'phonebook',
          'colleagues',
          'directory',
        ],
        onTap: () => _switchTab(3),
      ),
      _SearchResultItem(
        title: 'Keyboard',
        subtitle: 'Virtual keypad, typing tests & emoji pad',
        category: 'Tools',
        icon: Icons.keyboard_outlined,
        iconColor: const Color(0xFFEC4899),
        keywords: [
          'keyboard',
          'keypad',
          'typing',
          'keys',
          'emoji',
          'typewriter',
          'symbols',
        ],
        onTap: () => _switchTab(4),
      ),
      _SearchResultItem(
        title: 'Settings',
        subtitle: 'Theme preferences, dark mode & app options',
        category: 'Tools',
        icon: Icons.settings_outlined,
        iconColor: const Color(0xFF64748B),
        keywords: [
          'settings',
          'preferences',
          'dark mode',
          'light mode',
          'theme',
          'config',
        ],
        onTap: () => _switchTab(5),
      ),
      _SearchResultItem(
        title: 'Help & Support',
        subtitle: 'FAQs and support requests',
        category: 'Tools',
        icon: Icons.help_outline_rounded,
        iconColor: const Color(0xFF2563EB),
        keywords: ['help', 'support', 'faq', 'ticket', 'issue', 'contact'],
        onTap: () => _switchTab(6),
      ),
    ];

    if (q.isEmpty) {
      return allTools;
    }

    for (final tool in allTools) {
      if (tool.title.toLowerCase().contains(q) ||
          tool.subtitle.toLowerCase().contains(q) ||
          tool.keywords.any((k) => k.contains(q))) {
        results.add(tool);
      }
    }

    // 2. Contacts
    try {
      final contacts = context.read<ContactsProvider>().contacts;
      for (final c in contacts) {
        if (c.name.toLowerCase().contains(q) ||
            c.company.toLowerCase().contains(q) ||
            c.designation.toLowerCase().contains(q) ||
            c.email.toLowerCase().contains(q) ||
            c.phone.toLowerCase().contains(q) ||
            c.department.toLowerCase().contains(q)) {
          final subtitleParts = [
            if (c.designation.isNotEmpty) c.designation,
            if (c.company.isNotEmpty) c.company,
            if (c.email.isNotEmpty) c.email,
          ];
          results.add(
            _SearchResultItem(
              title: c.name,
              subtitle: subtitleParts.join(' • '),
              category: 'Contacts',
              icon: Icons.person_rounded,
              iconColor: const Color(0xFF10B981),
              onTap: () {
                _switchTab(3);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Selected contact: ${c.name}'),
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          );
        }
      }
    } catch (_) {}

    // 3. Notes
    try {
      final notes = context.read<NotesProvider>().notes;
      for (final n in notes) {
        if (n.title.toLowerCase().contains(q) ||
            n.content.toLowerCase().contains(q) ||
            n.category.toLowerCase().contains(q)) {
          final cleanContent = n.content.replaceAll('\n', ' ').trim();
          final snippet = cleanContent.length > 45
              ? '${cleanContent.substring(0, 45)}...'
              : cleanContent;
          results.add(
            _SearchResultItem(
              title: n.title.isNotEmpty ? n.title : 'Untitled Note',
              subtitle: '${n.category} • $snippet',
              category: 'Notes',
              icon: Icons.description_rounded,
              iconColor: const Color(0xFFF59E0B),
              onTap: () {
                _switchTab(2);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Selected note: ${n.title}'),
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          );
        }
      }
    } catch (_) {}

    // 4. Calendar Events
    try {
      final events = context.read<CalendarProvider>().events;
      for (final e in events) {
        if (e.title.toLowerCase().contains(q) ||
            e.description.toLowerCase().contains(q) ||
            e.category.toLowerCase().contains(q) ||
            e.location.toLowerCase().contains(q)) {
          results.add(
            _SearchResultItem(
              title: e.title,
              subtitle: '${e.category} • ${_formatEventDate(e.startTime)}',
              category: 'Calendar',
              icon: Icons.event_rounded,
              iconColor: const Color(0xFF8B5CF6),
              onTap: () {
                _switchTab(1);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Selected event: ${e.title}'),
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          );
        }
      }
    } catch (_) {}

    return results;
  }

  Widget _buildSearchResultsList(
    List<_SearchResultItem> results,
    bool isDark,
    String query, {
    VoidCallback? onItemTapped,
  }) {
    if (results.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 36,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
            const SizedBox(height: 10),
            Text(
              'No matches found for "$query"',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF334155),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Try searching for tools, contacts, notes, or calendar events.',
              style: TextStyle(
                fontSize: 11,
                color: isDark
                    ? const Color(0xFF64748B)
                    : const Color(0xFF94A3B8),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final Map<String, List<_SearchResultItem>> grouped = {};
    for (final item in results) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in grouped.entries) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                  : const Color(0xFFF8FAFC),
              child: Row(
                children: [
                  Text(
                    entry.key.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${entry.value.length}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF64748B)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
            for (final item in entry.value)
              InkWell(
                onTap: () {
                  onItemTapped?.call();
                  item.onTap();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: item.iconColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(item.icon, size: 18, color: item.iconColor),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.title,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (item.subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.subtitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 11,
                        color: isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showMobileSearchDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalContext) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = _searchController.text;
            final results = _getFilteredResults(query);

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.75,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF475569)
                          : const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: Color(0xFF94A3B8),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              autofocus: true,
                              onChanged: (_) => setModalState(() {}),
                              style: TextStyle(
                                fontSize: 14,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Search tools, contacts, notes...',
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF94A3B8),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_searchController.text.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                _searchController.clear();
                                setModalState(() {});
                              },
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: _buildSearchResultsList(
                      results,
                      isDark,
                      _searchController.text,
                      onItemTapped: () => Navigator.pop(modalContext),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildScreen(int index) {
    switch (index) {
      case 0:
        return CalculatorScreen(mobileTabNotifier: _calcMobileTabNotifier);
      case 1:
        return const CalendarScreen();
      case 2:
        return const NotesScreen();
      case 3:
        return const ContactsScreen();
      case 4:
        return const KeyboardScreen();
      case 5:
        return const SettingsScreen();
      case 6:
        return const HelpSupportScreen();
      case 7:
        return const LegalDocumentScreen.privacyPolicy();
      case 8:
        return const LegalDocumentScreen.termsAndConditions();
      default:
        return CalculatorScreen(mobileTabNotifier: _calcMobileTabNotifier);
    }
  }

  NotificationProvider? _getNotificationProvider({bool listen = true}) {
    try {
      return Provider.of<NotificationProvider>(context, listen: listen);
    } catch (_) {
      return null;
    }
  }

  IconData _getNotificationIcon(String? type) {
    if (type == null) return Icons.notifications_rounded;
    switch (type.toLowerCase()) {
      case 'calendar':
      case 'event':
      case 'meeting':
        return Icons.event_rounded;
      case 'contact':
      case 'contacts':
        return Icons.contacts_rounded;
      case 'note':
      case 'notes':
        return Icons.note_alt_rounded;
      case 'account':
      case 'auth':
      case 'security':
        return Icons.security_rounded;
      case 'system':
      case 'alert':
        return Icons.info_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _getNotificationColor(String? type, bool isDark) {
    if (type == null) return const Color(0xFF3B82F6);
    switch (type.toLowerCase()) {
      case 'calendar':
      case 'event':
      case 'meeting':
        return const Color(0xFF10B981);
      case 'contact':
      case 'contacts':
        return const Color(0xFF8B5CF6);
      case 'security':
      case 'alert':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFF3B82F6);
    }
  }

  void _showNotificationsPanel() {
    debugPrint(
      '[NotificationUI] Bell clicked, opening notification dropdown panel.',
    );
    final notifProvider = _getNotificationProvider(listen: false);
    if (notifProvider != null) {
      notifProvider.fetchNotifications();
    }

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    final bool isDesktop = screenWidth >= 768;

    if (isDesktop) {
      showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Notifications',
        barrierColor: Colors.black.withValues(alpha: 0.25),
        pageBuilder: (dialogContext, anim1, anim2) {
          final dialogHeight = MediaQuery.of(dialogContext).size.height;
          final dialogWidth = MediaQuery.of(dialogContext).size.width;
          final maxPanelHeight = (dialogHeight - 90).clamp(240.0, 520.0);
          final rightMargin = dialogWidth < 500 ? 16.0 : 64.0;
          return SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: dialogWidth < 420 ? (dialogWidth - 32) : 380,
                  constraints: BoxConstraints(maxHeight: maxPanelHeight),
                  margin: EdgeInsets.only(top: 64, right: rightMargin),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: isDark
                        ? Border.all(color: const Color(0xFF334155))
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.35 : 0.1,
                        ),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: _buildNotificationsContent(dialogContext, isDark),
                  ),
                ),
              ),
            ),
          );
        },
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.8,
            ),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: _buildNotificationsContent(sheetContext, isDark),
          );
        },
      );
    }
  }

  Widget _buildNotificationsContent(BuildContext panelContext, bool isDark) {
    return Consumer<NotificationProvider>(
      builder: (context, notifProvider, _) {
        final notifications = notifProvider.notifications;
        final unreadCount = notifProvider.unreadCount;
        final isLoading = notifProvider.isLoading;
        final hasError = notifProvider.hasError;
        final isEmpty = notifProvider.isEmpty;
        final isMarkingAll = notifProvider.isMarkingAllAsRead;

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Notifications',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          if (unreadCount > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF2563EB,
                                ).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$unreadCount new',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (unreadCount > 0)
                      TextButton(
                        onPressed: isMarkingAll
                            ? null
                            : () => notifProvider.markAllAsRead(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: isMarkingAll
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF2563EB),
                                ),
                              )
                            : const Text('Mark All Read'),
                      )
                    else
                      TextButton(
                        onPressed: null,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Mark All Read',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF64748B)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Divider(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),

              // Content states
              if (isLoading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Loading notifications...',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (hasError)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 36,
                    horizontal: 24,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFEF4444,
                            ).withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.error_outline_rounded,
                            size: 28,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          notifProvider.errorMessage ??
                              'Failed to load notifications.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF475569),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            if (notifProvider.errorMessage
                                    ?.toLowerCase()
                                    .contains('sign in') ==
                                true)
                              ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.of(panelContext).pop();
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const SignInScreen(),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.login_rounded, size: 16),
                                label: const Text('Sign In'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  elevation: 0,
                                ),
                              ),
                            ElevatedButton.icon(
                              onPressed: () => notifProvider.fetchNotifications(
                                forceRefresh: true,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Retry'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    notifProvider.errorMessage
                                            ?.toLowerCase()
                                            .contains('sign in') ==
                                        true
                                    ? (isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFE2E8F0))
                                    : const Color(0xFF2563EB),
                                foregroundColor:
                                    notifProvider.errorMessage
                                            ?.toLowerCase()
                                            .contains('sign in') ==
                                        true
                                    ? (isDark
                                          ? Colors.white
                                          : const Color(0xFF0F172A))
                                    : Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                elevation: 0,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              else if (isEmpty || notifications.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 40,
                    horizontal: 20,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF334155).withValues(alpha: 0.5)
                                : const Color(0xFFF1F5F9),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.notifications_none_rounded,
                            size: 32,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'All caught up!',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'No new notifications',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: notifications.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: isDark
                          ? const Color(0xFF334155).withValues(alpha: 0.5)
                          : const Color(0xFFF1F5F9),
                    ),
                    itemBuilder: (context, index) {
                      final item = notifications[index];
                      return _buildNotificationTile(
                        item,
                        notifProvider,
                        isDark,
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNotificationTile(
    NotificationModel item,
    NotificationProvider provider,
    bool isDark,
  ) {
    final isUnread = !item.isRead;
    final isMarking = provider.isItemMarkingRead(item.id);
    final iconData = _getNotificationIcon(item.type);
    final iconColor = _getNotificationColor(item.type, isDark);

    return InkWell(
      onTap: () {
        if (isUnread && !isMarking) {
          provider.markAsRead(item.id);
        }
      },
      child: Container(
        color: isUnread
            ? (isDark
                  ? const Color(0xFF1E3A8A).withValues(alpha: 0.15)
                  : const Color(0xFFF8FAFC))
            : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(iconData, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title.isNotEmpty ? item.title : 'Notification',
                    style: TextStyle(
                      fontWeight: isUnread ? FontWeight.bold : FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  if (item.message.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      item.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (item.timeAgo.isNotEmpty)
                  Text(
                    item.timeAgo,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? const Color(0xFF64748B)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                if (isUnread) ...[
                  const SizedBox(height: 6),
                  if (isMarking)
                    const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFF3B82F6),
                      ),
                    )
                  else
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF3B82F6),
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  AuthProvider? _getAuthProvider({bool listen = true}) {
    try {
      return Provider.of<AuthProvider>(context, listen: listen);
    } catch (_) {
      return null;
    }
  }

  void _showProfileMenu() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Profile',
      barrierColor: Colors.black.withValues(alpha: 0.25),
      pageBuilder: (dialogContext, anim1, anim2) {
        final auth = _getAuthProvider(listen: false);
        final user = auth?.user;
        final isLoading = auth?.isLoading ?? false;
        final hasError = auth?.hasError ?? false;

        final screenWidth = MediaQuery.of(dialogContext).size.width;
        final dialogWidth = screenWidth < 360 ? (screenWidth - 24) : 320.0;
        final rightMargin = screenWidth < 360 ? 12.0 : 20.0;

        return SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Container(
              width: dialogWidth,
              margin: EdgeInsets.only(top: 64, right: rightMargin),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: isDark ? 0.35 : 0.1,
                    ),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Material(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    border: isDark
                        ? Border.all(color: const Color(0xFF334155))
                        : Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 24),
                    if (isLoading) ...[
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Loading profile...',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Please wait',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ] else if (user != null) ...[
                      UserAvatar(user: user, radius: 36, fontSize: 22),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          user.displayName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          user.email,
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ] else if (hasError) ...[
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: Colors.red.withValues(alpha: 0.15),
                        child: const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.red,
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          auth?.errorMessage ?? 'Connection Error',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          auth?.retry();
                        },
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                    ] else ...[
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                        child: Icon(
                          Icons.person_outline,
                          size: 36,
                          color: isDark
                              ? Colors.white70
                              : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Not Signed In',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (user != null) ...[
                      OutlinedButton(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          final email = user.email;
                          final name = user.displayName;
                          final avatar = user.profilePictureUrl;
                          final accountType = user.accountType;

                          try {
                            final authStorage = auth?.authStorage ?? AuthStorage();
                            authStorage.getToken().then((token) {
                              if (token != null && token.isNotEmpty) {
                                TokenService.syncWithAuth(
                                  token: token,
                                  email: email,
                                  name: name,
                                  avatarUrl: avatar,
                                );
                              }
                            }).catchError((_) {});
                          } catch (_) {}

                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ManageAccountScreen(
                                initialEmail: email,
                                initialName: name,
                                initialAvatarUrl: avatar,
                                initialAccountType: accountType,
                              ),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 10,
                          ),
                        ),
                        child: Text(
                          'Manage your Account',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ElevatedButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SignInScreen(),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1D6EE5),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                            ),
                            child: const Text(
                              'Sign in to B2Auth',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              if (_currentIndex != 5) {
                                _previousIndex = _currentIndex;
                              }
                              setState(() {
                                _currentIndex = 5;
                                _mobileNavTab = 1;
                                _mobileToolOpened = true;
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                            ),
                            child: Text(
                              'Settings',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Divider(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFF1F5F9),
                      height: 1,
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.settings_outlined,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF334155),
                        size: 20,
                      ),
                      title: Text(
                        'Settings',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFE2E8F0)
                              : const Color(0xFF334155),
                        ),
                      ),
                      subtitle: Text(
                        'Preferences, theme & system',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                      dense: true,
                      onTap: () {
                        Navigator.pop(dialogContext);
                        if (_currentIndex != 5) {
                          _previousIndex = _currentIndex;
                        }
                        setState(() {
                          _currentIndex = 5;
                          _mobileNavTab = 1;
                          _mobileToolOpened = true;
                        });
                      },
                    ),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: TokenService.getSavedAccountsFromRegistry(),
                      builder: (context, snapshot) {
                        final list = snapshot.data ?? [];
                        final curEmail = user?.email.trim().toLowerCase() ?? '';
                        final others = list.where((a) {
                          final aEmail = a['email']?.toString().trim().toLowerCase() ?? '';
                          return aEmail.isNotEmpty && aEmail != curEmail;
                        }).toList();

                        if (others.isEmpty) return const SizedBox.shrink();

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Divider(
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFF1F5F9),
                              height: 1,
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 16, top: 12, bottom: 4),
                              child: Text(
                                'Other accounts',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            for (final acc in others) ...[
                              ListTile(
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: const Color(0xFF195BAC),
                                  child: Text(
                                    (acc['name']?.toString() ?? acc['email']?.toString() ?? '?')
                                        .substring(0, 1)
                                        .toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  acc['name']?.toString() ?? acc['email']?.toString() ?? '',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? const Color(0xFFE2E8F0)
                                        : const Color(0xFF334155),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  acc['email']?.toString() ?? '',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? const Color(0xFF64748B)
                                        : const Color(0xFF94A3B8),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                dense: true,
                                onTap: () async {
                                  Navigator.pop(dialogContext);
                                  await _switchToSavedAccount(acc, auth);
                                },
                              ),
                            ],
                            Divider(
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFF1F5F9),
                              height: 1,
                            ),
                          ],
                        );
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.person_add_outlined,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF334155),
                        size: 20,
                      ),
                      title: Text(
                        'Add another account',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFE2E8F0)
                              : const Color(0xFF334155),
                        ),
                      ),
                      dense: true,
                      onTap: () async {
                        Navigator.pop(dialogContext);
                        await _handleAddAnotherAccount(auth);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.person_remove_outlined,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF334155),
                        size: 20,
                      ),
                      title: Text(
                        'Sign out of this account',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFFE2E8F0)
                              : const Color(0xFF334155),
                        ),
                      ),
                      dense: true,
                      onTap: () async {
                        Navigator.pop(dialogContext);
                        await _signOutCurrentAccountOnly(auth);
                      },
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.logout_rounded,
                        color: Color(0xFFEF4444),
                        size: 20,
                      ),
                      title: const Text(
                        'Sign out of all accounts',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                      dense: true,
                      onTap: () async {
                        Navigator.pop(dialogContext);
                        await _signOutAllAccounts(auth);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    },
  );
}

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.of(context).size.width >= 900;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isOnHome = isWide
        ? _currentIndex == 0
        : (_mobileNavTab == 0 && !_mobileToolOpened);
    final bool isMobileProfileHome =
        !isWide && _mobileNavTab == 1 && !_mobileToolOpened;
    final bool showMobileBottomNav = !isWide && !_mobileToolOpened;

    return PopScope(
      canPop: isOnHome,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          _mobileNavTab = 0;
          _mobileToolOpened = false;
          _currentIndex = 0;
        });
      },
      child: Scaffold(
      key: _scaffoldKey,
      drawer: !isWide
          ? Drawer(
              width: 260,
              backgroundColor: isDark ? const Color(0xFF131A2B) : Colors.white,
              child: SafeArea(child: _buildSidebar(isDark, inDrawer: true)),
            )
          : null,
      backgroundColor: isDark
          ? const Color(0xFF0E131F)
          : const Color(0xFFF8FAFC),
      body: SafeArea(
        top: !isMobileProfileHome,
        child: Column(
          children: [
            // ─── Top Navigation Bar ──────────────────────────────────────────
            if (!isMobileProfileHome) _buildTopNavBar(isWide, isDark),

            // ─── Main Body Area (Sidebar + Content) ──────────────────────────
            Expanded(
              child: isWide
                  ? Row(
                      children: [
                        // Left Sidebar
                        _buildSidebar(isDark),

                        // Screen Content View
                        Expanded(
                          child: Container(
                            color: isDark
                                ? const Color(0xFF0E131F)
                                : const Color(0xFFF8FAFC),
                            padding: const EdgeInsets.all(20),
                            child: _buildScreen(_currentIndex),
                          ),
                        ),
                      ],
                    )
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: Padding(
                            padding: isMobileProfileHome
                                ? EdgeInsets.zero
                                : EdgeInsets.fromLTRB(
                                    (_mobileToolOpened && _currentIndex == 0)
                                        ? 4
                                        : 12,
                                    (_mobileToolOpened && _currentIndex == 0)
                                        ? 4
                                        : 12,
                                    (_mobileToolOpened && _currentIndex == 0)
                                        ? 4
                                        : 12,
                                    (_mobileToolOpened && _currentIndex == 0)
                                        ? 6
                                        : 0,
                                  ),
                            child: _buildMobileBody(isDark),
                          ),
                        ),
                        if (showMobileBottomNav)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: _buildBottomNav(isDark),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildTopNavBar(bool isWide, bool isDark) {
    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131A2B) : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          // Logo & App Name (or Back Arrow when inside a tool/Settings/Support on mobile)
          if (!isWide && (_mobileToolOpened || _currentIndex >= 5)) ...[
            IconButton(
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.arrow_back_rounded,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              tooltip: 'Back',
              onPressed: () {
                setState(() {
                  if (_currentIndex >= 5) {
                    _mobileNavTab = 1;
                    _mobileToolOpened = false;
                    _currentIndex = _previousIndex;
                  } else {
                    _mobileNavTab = 0;
                    _mobileToolOpened = false;
                  }
                });
              },
            ),
            const SizedBox(width: 4),
            if (_currentIndex == 0)
              Text(
                _titles[0],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              )
            else
              Expanded(
                child: Text(
                  _currentIndex == 5
                      ? 'Settings'
                      : (_currentIndex == 6
                            ? 'Help & Support'
                            : (_currentIndex == 7
                                  ? 'Privacy Policy'
                                  : (_currentIndex == 8
                                        ? 'Terms & Conditions'
                                        : (_currentIndex < _titles.length
                                              ? _titles[_currentIndex]
                                              : 'Bit tool')))),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                    letterSpacing: -0.2,
                  ),
                ),
              ),
          ] else ...[
            if (!isWide)
              IconButton(
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.menu_rounded,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  size: 22,
                ),
                tooltip: 'Menu',
                onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              ),
            if (isWide)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/bit_tool_logo.png',
                    height: 28,
                    width: 28,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.token_rounded,
                      color: Color(0xFF2563EB),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Bit tool',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              ),
          ],

          if (isWide) const SizedBox(width: 36),

          // Search Tools / Contacts Bar
          if (isWide)
            TapRegion(
              groupId: 'header_search',
              onTapOutside: (_) {
                _hideSearchOverlay();
                _searchFocusNode.unfocus();
              },
              child: CompositedTransformTarget(
                link: _searchLayerLink,
                child: Container(
                  width: 320,
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _searchFocusNode.hasFocus
                          ? const Color(0xFF3B82F6)
                          : (isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0)),
                      width: _searchFocusNode.hasFocus ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: _searchFocusNode.hasFocus
                            ? const Color(0xFF3B82F6)
                            : const Color(0xFF94A3B8),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('HeaderSearchField'),
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          onTap: () {
                            if (_searchOverlayEntry == null) {
                              _showSearchOverlay();
                            }
                          },
                          onChanged: (text) {
                            if (_searchOverlayEntry == null &&
                                _searchFocusNode.hasFocus) {
                              _showSearchOverlay();
                            }
                          },
                          onSubmitted: (query) {
                            final results = _getFilteredResults(query);
                            if (results.isNotEmpty) {
                              results.first.onTap();
                            }
                          },
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Search tools, contacts...',
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF94A3B8),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _searchController,
                        builder: (context, value, _) {
                          if (value.text.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return GestureDetector(
                            onTap: () {
                              _searchController.clear();
                            },
                            child: const Padding(
                              padding: EdgeInsets.only(left: 4),
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Mobile Tool Header: Calculator / Cross-App History switch on Calculator; hide Search & Bell inside tools
          if (!isWide && _mobileToolOpened && _currentIndex < 5) ...[
            if (_currentIndex == 0) ...[
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: _buildMobileCalcHeaderToggle(isDark),
                  ),
                ),
              ),
            ] else
              const Spacer(),
          ] else if (!isWide && (_currentIndex == 7 || _currentIndex == 8)) ...[
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _switchTab(_currentIndex == 7 ? 8 : 7),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _currentIndex == 7
                          ? Icons.description_outlined
                          : Icons.verified_user_outlined,
                      size: 16,
                      color: isDark
                          ? const Color(0xFF60A5FA)
                          : const Color(0xFF1D4ED8),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _currentIndex == 7
                          ? 'Terms & Conditions'
                          : 'Privacy Policy',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF60A5FA)
                            : const Color(0xFF1D4ED8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            if (isWide || (!_mobileToolOpened && _currentIndex < 5))
              const Spacer(),
            // Mobile Search Button (Home & Profile only)
            if (!isWide)
              IconButton(
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _showMobileSearchDialog,
                icon: Icon(
                  Icons.search_rounded,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  size: 20,
                ),
                tooltip: 'Search tools, contacts...',
              ),

            // Notification Bell (Home, Profile & Desktop)
            Builder(
              builder: (context) {
                final notifProvider = _getNotificationProvider(listen: true);
                final unreadCount = notifProvider?.unreadCount ?? 0;
                return IconButton(
                  padding: !isWide ? const EdgeInsets.all(6) : null,
                  constraints: !isWide
                      ? const BoxConstraints(minWidth: 32, minHeight: 32)
                      : null,
                  visualDensity: !isWide ? VisualDensity.compact : null,
                  style: !isWide
                      ? IconButton.styleFrom(
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        )
                      : null,
                  onPressed: _showNotificationsPanel,
                  icon: Badge(
                    isLabelVisible: unreadCount > 0,
                    label: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    backgroundColor: const Color(0xFFEF4444),
                    child: Icon(
                      Icons.notifications_none_rounded,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                      size: 20,
                    ),
                  ),
                  tooltip: 'Notifications',
                );
              },
            ),
          ],

          if (isWide) ...[
            const SizedBox(width: 8),

            // User Profile Pill (desktop/wide only; mobile uses bottom Profile tab)
            Builder(
              builder: (context) {
                final authProvider = _getAuthProvider(listen: true);
                final user = authProvider?.user;
                final isLoading = authProvider?.isLoading ?? false;

                return InkWell(
                onTap: () {
                  if (user == null && !isLoading) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SignInScreen()),
                    );
                  } else {
                    _showProfileMenu();
                  }
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isLoading) ...[
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Loading...',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ] else ...[
                        UserAvatar(user: user, radius: 14, fontSize: 11),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: Text(
                            user?.displayName ??
                                (authProvider?.hasError == true
                                    ? 'Error'
                                    : 'Sign in'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          ],
        ],
      ),
    );
  }

  Widget _buildMobileCalcHeaderToggle(bool isDark) {
    return ValueListenableBuilder<int>(
      valueListenable: _calcMobileTabNotifier,
      builder: (context, activeTab, _) {
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF334155)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _headerCalcTabPill(
                label: 'Calculator',
                selected: activeTab == 0,
                isDark: isDark,
                onTap: () => _calcMobileTabNotifier.value = 0,
              ),
              const SizedBox(width: 4),
              _headerCalcTabPill(
                label: 'Cross-App History',
                selected: activeTab == 1,
                isDark: isDark,
                onTap: () => _calcMobileTabNotifier.value = 1,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _headerCalcTabPill({
    required String label,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF2563EB) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? Colors.white
                : (isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildSidebar(bool isDark, {bool inDrawer = false}) {
    return Container(
      width: inDrawer ? double.infinity : 220,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131A2B) : Colors.white,
        border: inDrawer
            ? null
            : Border(
                right: BorderSide(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFE2E8F0),
                  width: 1,
                ),
              ),
      ),
      child: Column(
        children: [
          if (inDrawer) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
              child: Row(
                children: [
                  Image.asset(
                    'assets/bit_tool_logo.png',
                    height: 28,
                    width: 28,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.token_rounded,
                      color: Color(0xFF2563EB),
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Bit tool',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: isDark
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFE2E8F0),
            ),
            const SizedBox(height: 8),
          ] else
            const SizedBox(height: 12),

          // Main Navigation Items
          Expanded(
            child: ListView.builder(
              itemCount: _titles.length,
              itemBuilder: (context, i) {
                final isSelected = _currentIndex == i;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 3,
                  ),
                  child: InkWell(
                    onTap: () {
                      if (inDrawer) Navigator.of(context).pop();
                      _switchTab(i);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isDark
                                  ? const Color(0xFF2563EB).withValues(alpha: 0.22)
                                  : const Color(0xFFE8EFFC))
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _icons[i],
                            color: isSelected
                                ? (isDark
                                      ? const Color(0xFF60A5FA)
                                      : const Color(0xFF1D4ED8))
                                : (isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B)),
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _titles[i],
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontSize: 14,
                                color: isSelected
                                    ? (isDark
                                          ? const Color(0xFF60A5FA)
                                          : const Color(0xFF1D4ED8))
                                    : (isDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF334155)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Bottom Secondary Actions
          Divider(
            height: 1,
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
          ),
          const SizedBox(height: 8),

          _buildSidebarSecondaryItem(
            isDark: isDark,
            icon: Icons.settings_outlined,
            title: 'Settings',
            isSelected: _currentIndex == 5,
            onTap: () {
              if (inDrawer) Navigator.of(context).pop();
              _switchTab(5);
            },
          ),
          _buildSidebarSecondaryItem(
            isDark: isDark,
            icon: Icons.help_outline_rounded,
            title: 'Help & Support',
            isSelected: _currentIndex == 6,
            onTap: () {
              if (inDrawer) Navigator.of(context).pop();
              _switchTab(6);
            },
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  InkWell(
                    onTap: () => _switchTab(7),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        'Privacy Policy',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: _currentIndex == 7
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _currentIndex == 7
                              ? const Color(0xFF2563EB)
                              : (isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8)),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '•',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? const Color(0xFF64748B)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => _switchTab(8),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        'Terms',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: _currentIndex == 8
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _currentIndex == 8
                              ? const Color(0xFF2563EB)
                              : (isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildSidebarSecondaryItem({
    required bool isDark,
    required IconData icon,
    required String title,
    bool isSelected = false,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark
                      ? const Color(0xFF2563EB).withValues(alpha: 0.22)
                      : const Color(0xFFEFF6FF))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Icon(
                icon,
                color: isSelected
                    ? (isDark
                          ? const Color(0xFF60A5FA)
                          : const Color(0xFF2563EB))
                    : (isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B)),
                size: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected
                        ? (isDark
                              ? const Color(0xFF60A5FA)
                              : const Color(0xFF2563EB))
                        : (isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B)),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBody(bool isDark) {
    if (_mobileNavTab == 1) {
      if (_mobileToolOpened &&
          (_currentIndex == 5 ||
              _currentIndex == 6 ||
              _currentIndex == 7 ||
              _currentIndex == 8)) {
        return _buildScreen(_currentIndex);
      }
      return _buildMobileProfileView(isDark);
    }
    if (_mobileToolOpened) {
      return _buildScreen(_currentIndex);
    }
    return _buildMobileHomeDashboard(isDark);
  }

  Widget _buildMobileHomeDashboard(bool isDark) {
    final authProvider = _getAuthProvider(listen: true);
    final user = authProvider?.user;
    final greetingName = (user?.displayName.isNotEmpty == true)
        ? user!.displayName
        : (user?.email.isNotEmpty == true ? user!.email : 'there');

    final tools = [
      (
        title: 'Calculator',
        subtitle: 'Business & Scientific',
        icon: Icons.calculate_outlined,
        color: const Color(0xFF2563EB),
        tint: const Color(0xFFEFF6FF),
        index: 0,
      ),
      (
        title: 'Calendar',
        subtitle: 'Manage your schedule',
        icon: Icons.calendar_today_outlined,
        color: const Color(0xFF8B5CF6),
        tint: const Color(0xFFF5F3FF),
        index: 1,
      ),
      (
        title: 'Contacts',
        subtitle: 'Address book',
        icon: Icons.people_outline_rounded,
        color: const Color(0xFF10B981),
        tint: const Color(0xFFECFDF5),
        index: 3,
      ),
      (
        title: 'Notes',
        subtitle: 'Multilingual support',
        icon: Icons.description_outlined,
        color: const Color(0xFFEA580C),
        tint: const Color(0xFFFFF7ED),
        index: 2,
      ),
      (
        title: 'Keyboard',
        subtitle: 'Custom inputs',
        icon: Icons.keyboard_outlined,
        color: const Color(0xFF4F46E5),
        tint: const Color(0xFFEEF2FF),
        index: 4,
      ),
    ];

    return _wrapWithBlinkReload(
      scrollChild: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Text(
            'Welcome back, $greetingName',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'What would you like to do today?',
            style: TextStyle(
              fontSize: 13.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth < 310 ? 1 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: crossAxisCount == 1 ? 2.6 : 1.25,
                ),
                itemCount: tools.length,
                itemBuilder: (context, idx) {
                  final tool = tools[idx];
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        setState(() {
                          _currentIndex = tool.index;
                          _mobileNavTab = 0;
                          _mobileToolOpened = true;
                        });
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF131A2B) : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isDark
                                    ? tool.color.withValues(alpha: 0.18)
                                    : tool.tint,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(tool.icon, color: tool.color, size: 20),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  tool.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tool.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildMobileProfileView(bool isDark) {
    final authProvider = _getAuthProvider(listen: true);
    final user = authProvider?.user;
    final headerPrimary =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final headerDeep =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1);
    final headerText = isDark ? Colors.white : const Color(0xFF0F172A);
    final headerSubtext =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final accentIcon =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final accentBg = isDark
        ? const Color(0xFF334155).withValues(alpha: 0.45)
        : const Color(0xFFF1F5F9);

    return _wrapWithBlinkReload(
      scrollChild: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── Grey Profile Header (Edge-to-Edge) ───────────────────────
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                MediaQuery.paddingOf(context).top + 8,
                16,
                26,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [headerPrimary, headerDeep],
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(32),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Top bar with Settings gear
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.settings_outlined,
                          color: headerText,
                          size: 24,
                        ),
                        tooltip: 'Settings',
                        onPressed: () => _switchTab(5),
                      ),
                      const SizedBox(width: 40),
                    ],
                  ),

                  // Avatar
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.9),
                        width: 2.5,
                      ),
                    ),
                    child: UserAvatar(user: user, radius: 40, fontSize: 24),
                  ),
                  const SizedBox(height: 14),

                  // Name + Account Switcher Toggle
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() {
                        _isSwitchAccountExpanded = !_isSwitchAccountExpanded;
                        if (_isSwitchAccountExpanded &&
                            _cachedSavedAccounts.isEmpty) {
                          _savedAccountsFuture =
                              _loadSavedAccountsWithAvatars();
                        }
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              user?.displayName ?? 'Guest User',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: headerText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _isSwitchAccountExpanded
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            color: headerText,
                            size: 22,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Email
                  Text(
                    user?.email ?? 'Sign in to sync your tools & account',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: headerSubtext,
                    ),
                  ),

                  // Expandable Account Switcher inside Grey Header
                  if (_isSwitchAccountExpanded) ...[
                    const SizedBox(height: 16),
                    Divider(
                      height: 1,
                      color: headerText.withValues(alpha: 0.14),
                    ),
                    const SizedBox(height: 12),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      initialData: _cachedSavedAccounts.isNotEmpty
                          ? _cachedSavedAccounts
                          : null,
                      future: _savedAccountsFuture ??
                          _loadSavedAccountsWithAvatars(),
                      builder: (context, snapshot) {
                        final accounts =
                            snapshot.data ?? _cachedSavedAccounts;
                        final currentEmail =
                            user?.email.trim().toLowerCase() ?? '';

                        if (accounts.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'No other accounts added yet',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: headerText.withValues(alpha: 0.75),
                              ),
                            ),
                          );
                        }

                        return Column(
                          children: [
                            for (final acc in accounts)
                              Builder(
                                builder: (context) {
                                  final accEmail =
                                      (acc['email']?.toString() ?? '').trim();
                                  final accName =
                                      (acc['name']?.toString() ?? '').trim();
                                  final isCurrent =
                                      accEmail.toLowerCase() == currentEmail &&
                                          currentEmail.isNotEmpty;
                                  final displayName = accName.isNotEmpty
                                      ? accName
                                      : (accEmail.isNotEmpty
                                          ? accEmail.split('@').first
                                          : 'Account');
                                  final accAvatarUrl =
                                      (acc['avatarUrl']?.toString() ??
                                              acc['profilePictureUrl']
                                                  ?.toString() ??
                                              acc['avatar']?.toString() ??
                                              '')
                                          .trim();
                                  final accUser = isCurrent && user != null
                                      ? user
                                      : UserModel(
                                          id: 0,
                                          email: accEmail,
                                          fullName: displayName,
                                          profilePictureUrl:
                                              accAvatarUrl.isNotEmpty
                                                  ? accAvatarUrl
                                                  : null,
                                        );

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: isCurrent
                                          ? null
                                          : () => _switchToSavedAccount(
                                                acc,
                                                authProvider,
                                              ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: isDark
                                                ? (isCurrent ? 0.16 : 0.08)
                                                : (isCurrent ? 0.65 : 0.40),
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: Colors.white.withValues(
                                              alpha: isDark
                                                  ? (isCurrent ? 0.30 : 0.14)
                                                  : (isCurrent ? 0.85 : 0.55),
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            UserAvatar(
                                              user: accUser,
                                              radius: 17,
                                              fontSize: 13,
                                              backgroundColor: isCurrent
                                                  ? const Color(0xFF0F172A)
                                                  : const Color(0xFF475569),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    displayName,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: headerText,
                                                    ),
                                                  ),
                                                  Text(
                                                    accEmail,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: headerSubtext,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isCurrent)
                                              Icon(
                                                Icons.check_circle_rounded,
                                                color: headerText,
                                                size: 20,
                                              )
                                            else
                                              Icon(
                                                Icons.chevron_right_rounded,
                                                color: headerText,
                                                size: 20,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 18),

            // ─── Action Cards ──────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildProfileActionCard(
                    isDark: isDark,
                    icon: user != null
                        ? Icons.manage_accounts_outlined
                        : Icons.login_rounded,
                    iconColor: accentIcon,
                    iconBg: accentBg,
                    title: user != null ? 'Manage Account' : 'Sign In',
                    onTap: () {
                      if (user != null) {
                        final email = user.email;
                        final name = user.displayName;
                        final avatar = user.profilePictureUrl;
                        final accountType = user.accountType;

                        try {
                          final authStorage =
                              authProvider?.authStorage ?? AuthStorage();
                          authStorage.getToken().then((token) {
                            if (token != null && token.isNotEmpty) {
                              TokenService.syncWithAuth(
                                token: token,
                                email: email,
                                name: name,
                                avatarUrl: avatar,
                              );
                            }
                          }).catchError((_) {});
                        } catch (_) {}

                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ManageAccountScreen(
                              initialEmail: email,
                              initialName: name,
                              initialAvatarUrl: avatar,
                              initialAccountType: accountType,
                            ),
                          ),
                        );
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SignInScreen(),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),

                  _buildProfileActionCard(
                    isDark: isDark,
                    icon: Icons.person_add_outlined,
                    iconColor: accentIcon,
                    iconBg: accentBg,
                    title: 'Add another account',
                    onTap: () => _handleAddAnotherAccount(authProvider),
                  ),

                  if (user != null) ...[
                    const SizedBox(height: 12),
                    _buildProfileActionCard(
                      isDark: isDark,
                      icon: Icons.logout_rounded,
                      iconColor: const Color(0xFFD97706),
                      iconBg: isDark
                          ? const Color(0xFFD97706).withValues(alpha: 0.18)
                          : const Color(0xFFFEF3C7),
                      title: 'Sign out of this account',
                      titleColor: const Color(0xFFD97706),
                      trailingColor: const Color(0xFFD97706),
                      onTap: () => _signOutCurrentAccountOnly(authProvider),
                    ),
                    const SizedBox(height: 12),
                    _buildProfileActionCard(
                      isDark: isDark,
                      icon: Icons.power_settings_new_rounded,
                      iconColor: const Color(0xFFEF4444),
                      iconBg: isDark
                          ? const Color(0xFFEF4444).withValues(alpha: 0.18)
                          : const Color(0xFFFEE2E2),
                      title: 'Sign out of all accounts',
                      titleColor: const Color(0xFFEF4444),
                      trailingColor: const Color(0xFFEF4444),
                      onTap: () => _signOutAllAccounts(authProvider),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileActionCard({
    required bool isDark,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    Color? titleColor,
    Color? trailingColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: isDark ? const Color(0xFF131A2B) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: titleColor ??
                        (isDark ? Colors.white : const Color(0xFF0F172A)),
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: trailingColor ??
                    (isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B)),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav(bool isDark) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF131A2B) : Colors.white)
                .withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(
              color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildFloatingNavPill(
                isDark: isDark,
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: 'Home',
                isSelected: _mobileNavTab == 0,
                onTap: () {
                  setState(() {
                    _mobileNavTab = 0;
                    _mobileToolOpened = false;
                  });
                },
              ),
              _buildFloatingNavPill(
                isDark: isDark,
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: 'Profile',
                isSelected: _mobileNavTab == 1,
                onTap: () {
                  setState(() {
                    _mobileNavTab = 1;
                    _mobileToolOpened = false;
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingNavPill({
    required bool isDark,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    const activeYellow = Color(0xFFFACC15);
    const activeText = Color(0xFF0F172A);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? activeYellow : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isSelected ? activeIcon : icon,
                size: 20,
                color: isSelected
                    ? activeText
                    : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected
                        ? activeText
                        : (isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF475569)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
