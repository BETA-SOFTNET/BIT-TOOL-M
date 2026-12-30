import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../features/calculator/models/cross_app_history_models.dart';
import '../api/api_exceptions.dart';
import '../models/calculator_models.dart';
import '../services/calculator_api_service.dart';
import 'auth_provider.dart';
import 'session_provider.dart';

/// Status of calculator history collection state.
enum CalculatorStatus {
  initial,
  loading,
  loaded,
  error,
}

/// Centralized state management for Calculator:
/// - In-memory calculation tape workspace (Beta Calc)
/// - GST, Discount, Currency, Compare mode
/// - Backend-persisted sessions and tape items (Standard & Compare)
/// - Multi-account data isolation and synchronization
class CalculatorProvider extends ChangeNotifier {
  final CalculatorApiService _apiService;
  final SessionProvider? sessionProvider;

  // --- Workspace: Tape state ---
  final List<TapeEntry> _tapeEntries = [];
  String _currentInput = '0';
  int? _cursorPosition;
  bool _hasTypedInput = false;
  String _pendingOperator = '+'; // default operator for next entry
  double _runningTotal = 0.0;
  bool _hasBase = false;

  // --- Workspace: Mode state ---
  CalcMode _activeMode = CalcMode.gst;
  CurrencyType _currencyType = CurrencyType.inr;
  bool _showScientific = false;

  // --- Workspace: Set Base ---
  String _setBaseValue = '0';

  // --- Workspace: Price Comparison ---
  final List<ComparisonRow> _comparisonRows = [];
  final List<String> _comparisonSides = ['A', 'B'];

  // --- Currency conversion rate ---
  final double _simulatedUsdRate = 83.0;

  // --- Legacy / display fields ---
  String _display = '0';
  String _equation = '';
  final List<String> _history = [];
  final List<HistorySection> _historySections = [];
  String? _activeHistorySessionId;

  // --- API State: Sessions & Compare ---
  CalculatorStatus _status = CalculatorStatus.initial;
  List<CalculatorSession> _sessions = [];
  List<CalculatorSession> _allSessions = [];
  List<CompareSession> _compareSessions = [];
  String? _errorMessage;
  bool _isSavingTape = false;
  bool _isSavingCompare = false;
  bool _isDeleting = false;

  // Monotonic counters to discard stale async responses
  int _activeHistoryRequestId = 0;
  int _activeCompareRequestId = 0;

  // Account tracking for multi-account isolation
  String? _currentUserId;
  AuthProvider? _authProvider;

  // Active backend session & sequential persistence queue for real-time auto-save
  String? _activeBackendSessionId;
  int _persistenceEpoch = 0;
  Future<void> _persistenceQueue = Future.value();
  String? _lastSaveError;

  // In-flight request deduplication
  Future<void>? _pendingHistoryFetch;
  Future<void>? _pendingCompareFetch;

  CalculatorProvider([
    this.sessionProvider,
    CalculatorApiService? apiService,
    AuthProvider? authProvider,
    List<CalculatorSession>? initialSessions,
  ]) : _apiService = apiService ?? CalculatorApiService() {
    if (initialSessions != null) {
      _sessions = List.from(initialSessions);
      _allSessions = List.from(initialSessions);
      _status = CalculatorStatus.loaded;
    }
    if (authProvider != null) {
      updateAuth(authProvider);
    }
  }

  // --- Workspace Getters ---
  List<TapeEntry> get tapeEntries => List.unmodifiable(_tapeEntries);
  String get currentInput => _currentInput;
  int get cursorPosition =>
      (_cursorPosition ?? _currentInput.length).clamp(0, _currentInput.length);

  /// Updates the active editing cursor index within [currentInput].
  void setCursorPosition(int position) {
    _cursorPosition = position.clamp(0, _currentInput.length);
  }
  String get pendingOperator => _pendingOperator;
  double get runningTotal => _runningTotal;
  bool get hasBase => _hasBase;
  CalcMode get activeMode => _activeMode;
  CurrencyType get currencyType => _currencyType;
  bool get showScientific => _showScientific;
  String get setBaseValue => _setBaseValue;
  List<ComparisonRow> get comparisonRows => List.unmodifiable(_comparisonRows);
  List<String> get comparisonSides => List.unmodifiable(_comparisonSides);
  double get simulatedUsdRate => _simulatedUsdRate;

  String get display => _display;
  String get equation => _equation;
  List<String> get history => List.unmodifiable(_history);
  List<HistorySection> get historySections =>
      List.unmodifiable(_historySections);

  // --- API Getters ---
  CalculatorStatus get status => _status;
  List<CalculatorSession> get sessions => List.unmodifiable(_sessions);
  List<CalculatorSession> get allSessions => List.unmodifiable(_allSessions);
  List<CompareSession> get compareSessions =>
      List.unmodifiable(_compareSessions);
  String? get errorMessage => _errorMessage;
  bool get isLoadingHistory => _status == CalculatorStatus.loading;
  bool get hasHistoryError => _status == CalculatorStatus.error;
  bool get isHistoryLoaded => _status == CalculatorStatus.loaded;
  bool get isSavingTape => _isSavingTape;
  bool get isSavingCompare => _isSavingCompare;
  bool get isDeleting => _isDeleting;
  String? get lastSaveError => _lastSaveError;

  AuthProvider? get authProvider => _authProvider;

  // ==========================================
  // Multi-Account Synchronization & Isolation
  // ==========================================

  /// Handles account switching and data isolation between users.
  void updateAuth(AuthProvider authProvider) {
    _authProvider = authProvider;
    final user = authProvider.user;
    final emailKey = user?.email.trim().toLowerCase();
    final newUserId = (emailKey != null && emailKey.isNotEmpty)
        ? emailKey
        : user?.id.toString();

    if (!authProvider.isAuthenticated || newUserId == null) {
      if (_currentUserId != null ||
          _sessions.isNotEmpty ||
          _tapeEntries.isNotEmpty ||
          _hasBase ||
          _comparisonRows.isNotEmpty ||
          _display != '0') {
        if (kDebugMode) {
          debugPrint(
            '[CalculatorProvider] User signed out. Invalidating calculator state.',
          );
        }
        _invalidateState();
      }
      _currentUserId = null;
      return;
    }

    if (newUserId != _currentUserId) {
      if (kDebugMode) {
        debugPrint(
          '[CalculatorProvider] Account changed: previous=$_currentUserId -> new=$newUserId. Invalidating state and fetching history.',
        );
      }
      _invalidateState();
      _currentUserId = newUserId;
      fetchHistory(forceRefresh: true);
      fetchCompareHistory(forceRefresh: true);
    }
  }

  void _invalidateState() {
    _activeHistoryRequestId++;
    _activeCompareRequestId++;
    _pendingHistoryFetch = null;
    _pendingCompareFetch = null;

    // Clear API history state
    _activeBackendSessionId = null;
    _persistenceEpoch++;
    _sessions = [];
    _allSessions = [];
    _compareSessions = [];
    _historySections.clear();
    _activeHistorySessionId = null;
    _history.clear();
    _status = CalculatorStatus.initial;
    _errorMessage = null;
    _lastSaveError = null;
    _isSavingTape = false;
    _isSavingCompare = false;
    _isDeleting = false;

    // Clear in-memory calculation workspace so previous account's
    // calculations never leak into another account.
    _tapeEntries.clear();
    _currentInput = '0';
    _cursorPosition = null;
    _hasTypedInput = false;
    _pendingOperator = '+';
    _runningTotal = 0.0;
    _hasBase = false;
    _setBaseValue = '0';
    _display = '0';
    _equation = '';
    _activeMode = CalcMode.gst;
    _showScientific = false;
    _comparisonRows.clear();
    _comparisonSides
      ..clear()
      ..addAll(['A', 'B']);

    notifyListeners();
  }

  // ==========================================
  // Cross-App Grouping (Derived from API Data)
  // ==========================================

  /// Derives cross-app items and counts strictly from API-persisted sessions.
  ///
  /// Guarantees that BNX Mail, Bit Tool, Cliks, and Cliks Business
  /// reflect real session counts with zero fabricated records.
  List<CrossAppItem> get crossAppItems {
    final Map<String, List<CrossAppTape>> appTapesMap = {
      'bnx_mail': [],
      'bit_tool': [],
      'cliks': [],
      'cliks_business': [],
    };

    final Map<String, String> appNameMap = {
      'bnx_mail': 'BNX Mail',
      'bit_tool': 'Bit tool',
      'cliks': 'Cliks',
      'cliks_business': 'Cliks Business',
    };

    final source = _allSessions.isNotEmpty ? _allSessions : _sessions;
    for (final session in source) {
      final appKey = _normalizeAppKey(session.applicationName, session.title);
      final tape = session.toCrossAppTape();

      if (appTapesMap.containsKey(appKey)) {
        appTapesMap[appKey]!.add(tape);
      } else {
        // Dynamic app returned by backend
        appTapesMap[appKey] = [tape];
        appNameMap[appKey] = session.applicationName.isNotEmpty
            ? session.applicationName
            : appKey;
      }
    }

    // Build lookup for createdAt timestamps so tapes sort newest-first
    final Map<String, DateTime?> createdAtById = {};
    for (final session in source) {
      createdAtById[session.id] = session.createdAt ?? session.updatedAt;
    }

    // Sort tapes descending by timestamp (fallback to id when missing/equal)
    for (final tapes in appTapesMap.values) {
      tapes.sort((a, b) {
        final dtA = createdAtById[a.id];
        final dtB = createdAtById[b.id];
        if (dtA != null && dtB != null) {
          final cmp = dtB.compareTo(dtA);
          if (cmp != 0) return cmp;
        } else if (dtA != null) {
          return -1;
        } else if (dtB != null) {
          return 1;
        }
        return b.id.compareTo(a.id);
      });
    }

    // Build the ordered items list
    final List<CrossAppItem> items = [];
    final standardKeys = ['bnx_mail', 'bit_tool', 'cliks', 'cliks_business'];

    for (final key in standardKeys) {
      items.add(
        CrossAppItem(
          id: key,
          name: appNameMap[key]!,
          iconKey: key,
          tapes: appTapesMap[key]!,
        ),
      );
    }

    // Add any non-standard apps that the API may have returned
    appTapesMap.forEach((key, tapes) {
      if (!standardKeys.contains(key)) {
        items.add(
          CrossAppItem(
            id: key,
            name: appNameMap[key] ?? key,
            iconKey: key,
            tapes: tapes,
          ),
        );
      }
    });

    return List.unmodifiable(items);
  }

  String _normalizeAppKey(String appName, String title) {
    final lowerApp = appName.trim().toLowerCase();
    final lowerTitle = title.trim().toLowerCase();

    if (lowerApp.contains('bnx') || lowerTitle.contains('bnx mail') || lowerTitle.contains('[bnx mail]')) {
      return 'bnx_mail';
    }
    if (lowerApp.contains('cliks business') || lowerTitle.contains('cliks business') || lowerTitle.contains('[cliks business]')) {
      return 'cliks_business';
    }
    if (lowerApp.contains('cliks') || lowerTitle.contains('cliks') || lowerTitle.contains('[cliks]')) {
      return 'cliks';
    }
    return 'bit_tool';
  }

  // ==========================================
  // Standard Calculator History API Operations
  // ==========================================

  /// Fetches saved calculator history from GET /history.
  Future<void> fetchHistory({bool forceRefresh = false}) {
    if (!forceRefresh && _pendingHistoryFetch != null) {
      return _pendingHistoryFetch!;
    }
    _pendingHistoryFetch = _executeFetchHistory();
    return _pendingHistoryFetch!;
  }

  Future<void> _executeFetchHistory() async {
    final requestId = ++_activeHistoryRequestId;
    _status = CalculatorStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _apiService.getHistory().catchError((e) {
          if (kDebugMode) {
            debugPrint('[CalculatorProvider] getHistory error: $e');
          }
          return <CalculatorSession>[];
        }),
        _apiService.getHistoryAll().catchError((e) {
          if (kDebugMode) {
            debugPrint('[CalculatorProvider] getHistoryAll error: $e');
          }
          return <CalculatorSession>[];
        }),
      ]);
      if (requestId != _activeHistoryRequestId) return;

      final standard = results[0];
      final all = results[1];

      final mergedMap = <String, CalculatorSession>{};
      for (final s in standard) {
        mergedMap[s.id] = s;
      }
      for (final s in all) {
        mergedMap[s.id] = s;
      }

      _sessions = standard.isNotEmpty ? standard : (all.isNotEmpty ? all : []);
      _allSessions = mergedMap.values.toList();
      _syncHistorySectionsFromSessions();

      _status = CalculatorStatus.loaded;
      notifyListeners();
    } catch (e) {
      if (requestId != _activeHistoryRequestId) return;
      _status = CalculatorStatus.error;
      _errorMessage = _resolveErrorMessage(e);
      notifyListeners();
    } finally {
      _pendingHistoryFetch = null;
    }
  }

  /// Fetches details for a specific session by ID (GET /sessions/:id).
  Future<CalculatorSession> fetchSessionDetails(String id) async {
    try {
      final session = await _apiService.getSessionById(id);
      final index = _sessions.indexWhere((s) => s.id == id);
      if (index != -1) {
        _sessions[index] = session;
        notifyListeners();
      }
      return session;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Error fetching session details $id: $e');
      }
      rethrow;
    }
  }

  /// Synchronizes `_historySections` from backend-persisted `_sessions` /
  /// `_allSessions` so the in-calculator History Logs view reflects real
  /// backend records while preserving any unsaved comparison sections.
  void _syncHistorySectionsFromSessions() {
    final source = _allSessions.isNotEmpty ? _allSessions : _sessions;
    final sorted = List<CalculatorSession>.from(source)
      ..sort((a, b) {
        final dtA = a.createdAt ?? a.updatedAt;
        final dtB = b.createdAt ?? b.updatedAt;
        if (dtA != null && dtB != null) return dtB.compareTo(dtA);
        if (dtA != null) return -1;
        if (dtB != null) return 1;
        return b.id.compareTo(a.id);
      });

    final comparisonSections = _historySections
        .where((s) => s.type == CalculationType.comparison)
        .toList();

    final mapped = sorted
        .where((s) => s.items.isNotEmpty)
        .map(
          (s) => HistorySection(
            id: s.id,
            timestamp: s.createdAt ?? s.updatedAt ?? DateTime.now(),
            tapeEntries: s.items.map((item) => item.toTapeEntry()).toList(),
            type: CalculationType.tape,
            totalValue: s.totalAmount ??
                (s.items.isNotEmpty ? s.items.last.runningTotal : 0.0),
          ),
        )
        .toList();

    _historySections
      ..clear()
      ..addAll(mapped)
      ..addAll(comparisonSections);
  }

  void _upsertLocalSession(CalculatorSession session) {
    final sIdx = _sessions.indexWhere((s) => s.id == session.id);
    if (sIdx != -1) {
      _sessions[sIdx] = session;
    } else {
      _sessions.insert(0, session);
    }

    final aIdx = _allSessions.indexWhere((s) => s.id == session.id);
    if (aIdx != -1) {
      _allSessions[aIdx] = session;
    } else {
      _allSessions.insert(0, session);
    }

    _syncHistorySectionsFromSessions();
    if (_status == CalculatorStatus.initial || _status == CalculatorStatus.error) {
      _status = CalculatorStatus.loaded;
    }
    notifyListeners();
  }

  /// Persists a newly committed [TapeEntry] to the backend calculator API
  /// (`POST /sessions` on first item, then `POST /sessions/:id/items`)
  /// strictly in order, without blocking the UI.
  ///
  /// Matches the exact web payload:
  /// - `POST /sessions`: `{title, mode, currency}`
  /// - `POST /sessions/:id/items`: `{sequence, value, operator, runningTotal, label}`
  void _enqueuePersistTapeEntry(TapeEntry entry, {required int sequence}) {
    // Skip auto-persistence when no AuthProvider is attached (isolated unit tests).
    if (_authProvider == null) return;
    if (!entry.value.isFinite || !entry.runningTotal.isFinite) return;

    final epoch = _persistenceEpoch;
    final modeStr =
        (_activeMode == CalcMode.gst || _activeMode == CalcMode.discount)
            ? 'business'
            : 'standard';
    final currencyStr = _currencyType == CurrencyType.usd ? 'USD' : 'INR';
    final op = entry.isBase
        ? '='
        : (entry.operator == '×' || entry.operator == 'x'
              ? '*'
              : (entry.operator == '÷' ? '/' : entry.operator));
    final label = entry.isBase
        ? (entry.label?.trim().isNotEmpty == true
              ? entry.label!.trim()
              : 'Base Amount')
        : (entry.label ?? entry.presetTag ?? '');

    _persistenceQueue = _persistenceQueue.then((_) async {
      if (epoch != _persistenceEpoch) return;
      try {
        CalculatorSession? currentSession;
        if (_activeBackendSessionId == null) {
          final now = DateTime.now();
          final timeStr =
              '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
          final created = await _apiService.createSession(
            title: 'Tape - $timeStr',
            mode: modeStr,
            currency: currencyStr,
          );
          if (created.id.trim().isEmpty) {
            throw StateError('POST /sessions returned an empty session id.');
          }
          if (epoch != _persistenceEpoch) return;
          _activeBackendSessionId = created.id;
          currentSession = created;
          if (kDebugMode) {
            debugPrint(
              '[CalculatorProvider] Auto-persist created session: ${created.id} (${created.title})',
            );
          }
        } else {
          final existingIdx =
              _sessions.indexWhere((s) => s.id == _activeBackendSessionId);
          if (existingIdx != -1) {
            currentSession = _sessions[existingIdx];
          }
        }

        final sessionId = _activeBackendSessionId!;
        final savedItem = await _apiService.addSessionItem(
          sessionId: sessionId,
          sequence: sequence,
          value: entry.value,
          operator: op,
          runningTotal: entry.runningTotal,
          label: label,
        );

        if (kDebugMode) {
          debugPrint(
            '[CalculatorProvider] Auto-persist added item seq=$sequence to session=$sessionId (item=${savedItem.id})',
          );
        }

        if (epoch != _persistenceEpoch) return;
        _lastSaveError = null;

        // Immediately reflect the persisted session/item in local state so
        // both Cross-App History and Calculation Logs update without flicker.
        if (currentSession != null) {
          final updatedItems = List<CalculatorTapeItem>.from(currentSession.items)
            ..removeWhere((i) => i.id == savedItem.id || i.sequence == savedItem.sequence)
            ..add(savedItem)
            ..sort((a, b) => a.sequence.compareTo(b.sequence));
          _upsertLocalSession(
            currentSession.copyWith(
              items: updatedItems,
              itemCount: updatedItems.length,
              totalAmount: savedItem.runningTotal,
              updatedAt: savedItem.createdAt ?? DateTime.now(),
            ),
          );
        } else {
          // Fallback: refresh from server if session wasn't cached locally.
          fetchHistory(forceRefresh: true);
        }
      } on UnauthorizedException catch (e) {
        _lastSaveError = e.message;
        if (kDebugMode) {
          debugPrint('[CalculatorProvider] Auto-persist skipped (unauthorized): $e');
        }
      } catch (e) {
        _lastSaveError = _resolveErrorMessage(e);
        if (kDebugMode) {
          debugPrint('[CalculatorProvider] Auto-persist FAILED: $e');
        }
        notifyListeners();
      }
    });
  }

  /// Saves the current workspace tape entries as a persistent session (POST /sessions).
  Future<CalculatorSession?> saveTapeSession({
    String? title,
    String? applicationName,
  }) async {
    if (_tapeEntries.isEmpty) return null;

    await _persistenceQueue;
    if (_activeBackendSessionId != null) {
      final existingIdx =
          _sessions.indexWhere((s) => s.id == _activeBackendSessionId);
      if (existingIdx != -1) {
        return _sessions[existingIdx];
      }
      try {
        return await fetchSessionDetails(_activeBackendSessionId!);
      } catch (_) {}
    }

    _isSavingTape = true;
    notifyListeners();

    try {
      final now = DateTime.now();
      final timeStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
      final defaultTitle = 'Tape - $timeStr';
      final finalTitle = title?.trim().isNotEmpty == true ? title!.trim() : defaultTitle;

      // 1. Create the session (matching web payload; only include applicationName if supplied)
      final createdSession = await _apiService.createSession(
        title: finalTitle,
        mode: (_activeMode == CalcMode.gst || _activeMode == CalcMode.discount)
            ? 'business'
            : 'standard',
        currency: _currencyType == CurrencyType.usd ? 'USD' : 'INR',
        applicationName: applicationName,
      );

      // 2. Add each tape item
      final savedItems = <CalculatorTapeItem>[];
      for (int i = 0; i < _tapeEntries.length; i++) {
        final entry = _tapeEntries[i];
        final op = entry.isBase
            ? '='
            : (entry.operator == '×' || entry.operator == 'x'
                  ? '*'
                  : (entry.operator == '÷'
                        ? '/'
                        : (entry.operator.isEmpty ? '+' : entry.operator)));
        final label = entry.isBase
            ? (entry.label?.trim().isNotEmpty == true
                  ? entry.label!.trim()
                  : 'Base Amount')
            : (entry.label ?? entry.presetTag ?? '');
        final savedItem = await _apiService.addSessionItem(
          sessionId: createdSession.id,
          sequence: i + 1,
          value: entry.value,
          operator: op,
          runningTotal: entry.runningTotal,
          label: label,
        );
        savedItems.add(savedItem);
      }

      final fullSession = createdSession.copyWith(
        items: savedItems,
        itemCount: savedItems.length,
        totalAmount: _runningTotal,
      );

      _activeBackendSessionId = fullSession.id;
      _lastSaveError = null;
      _upsertLocalSession(fullSession);

      sessionProvider?.logActivity(
        iconName: 'calculate',
        device: 'Current Device',
        module: 'Calculator',
        duration: '220ms',
        status: 'Success',
        description: 'Saved tape session: "$finalTitle"',
        category: 'Calculator',
      );

      return fullSession;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to save tape session: $e');
      }
      rethrow;
    } finally {
      _isSavingTape = false;
      notifyListeners();
    }
  }

  /// Loads saved cross-app tape into the active calculator workspace.
  void loadFromCrossAppTape(CrossAppTape tape) {
    clearAll();
    if (tape.steps.isEmpty) return;

    for (int i = 0; i < tape.steps.length; i++) {
      final step = tape.steps[i];
      final isBase = i == 0;
      if (isBase) {
        _runningTotal = step.value;
        _hasBase = true;
        _tapeEntries.add(
          TapeEntry(
            id: step.id.isNotEmpty
                ? step.id
                : DateTime.now().millisecondsSinceEpoch.toString(),
            operator: step.operator.isNotEmpty ? step.operator : '=',
            value: step.value,
            runningTotal: step.runningTotal != 0.0 ? step.runningTotal : step.value,
            isBase: true,
            label: step.label,
          ),
        );
      } else {
        _tapeEntries.add(
          TapeEntry(
            id: step.id.isNotEmpty
                ? step.id
                : '${DateTime.now().millisecondsSinceEpoch}_$i',
            operator: step.operator.isNotEmpty ? step.operator : '+',
            value: step.value,
            runningTotal: step.runningTotal,
            isBase: false,
            label: step.label,
          ),
        );
      }
    }
    _runningTotal = tape.totalAmount != 0.0
        ? tape.totalAmount
        : (_tapeEntries.isNotEmpty ? _tapeEntries.last.runningTotal : 0.0);
    _display = _formatNumber(_runningTotal);
    notifyListeners();
  }

  /// Deletes a calculator session (DELETE /sessions/:id).
  Future<void> deleteSession(String id) async {
    _isDeleting = true;
    notifyListeners();

    try {
      await _apiService.deleteSession(id);
      _sessions.removeWhere((s) => s.id == id);
      _allSessions.removeWhere((s) => s.id == id);
      if (_activeBackendSessionId == id) {
        _activeBackendSessionId = null;
        _persistenceEpoch++;
      }
      _syncHistorySectionsFromSessions();

      sessionProvider?.logActivity(
        iconName: 'delete',
        device: 'Current Device',
        module: 'Calculator',
        duration: '150ms',
        status: 'Success',
        description: 'Deleted calculator session $id',
        category: 'Calculator',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to delete session $id: $e');
      }
      rethrow;
    } finally {
      _isDeleting = false;
      notifyListeners();
    }
  }

  /// Clears all standard calculator sessions (DELETE /sessions).
  Future<void> clearAllSessions() async {
    _isDeleting = true;
    notifyListeners();

    try {
      await _apiService.clearAllSessions();
      _sessions.clear();
      _allSessions.clear();
      _activeBackendSessionId = null;
      _persistenceEpoch++;
      _syncHistorySectionsFromSessions();

      sessionProvider?.logActivity(
        iconName: 'delete_sweep',
        device: 'Current Device',
        module: 'Calculator',
        duration: '200ms',
        status: 'Success',
        description: 'Cleared all calculator history sessions',
        category: 'Calculator',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to clear all sessions: $e');
      }
      rethrow;
    } finally {
      _isDeleting = false;
      notifyListeners();
    }
  }

  // ==========================================
  // Compare Mode History API Operations
  // ==========================================

  /// Fetches comparison history from GET /compare/history.
  Future<void> fetchCompareHistory({bool forceRefresh = false}) {
    if (!forceRefresh && _pendingCompareFetch != null) {
      return _pendingCompareFetch!;
    }
    _pendingCompareFetch = _executeFetchCompareHistory();
    return _pendingCompareFetch!;
  }

  Future<void> _executeFetchCompareHistory() async {
    final requestId = ++_activeCompareRequestId;
    try {
      final fetched = await _apiService.getCompareHistory();
      if (requestId != _activeCompareRequestId) return;
      _compareSessions = fetched;
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Error fetching compare history: $e');
      }
    } finally {
      _pendingCompareFetch = null;
    }
  }

  /// Saves the current workspace comparison rows as a compare session (POST /compare/sessions).
  Future<CompareSession?> saveCompareSession({String? title}) async {
    if (_comparisonRows.isEmpty) return null;

    _isSavingCompare = true;
    notifyListeners();

    try {
      final now = DateTime.now();
      final timeStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final finalTitle = title?.trim().isNotEmpty == true
          ? title!.trim()
          : 'Comparison - $timeStr';

      final created = await _apiService.createCompareSession(
        title: finalTitle,
        mode: 'compare',
        currency: _currencyType == CurrencyType.usd ? 'USD' : 'INR',
      );

      final savedItems = <CompareItem>[];
      for (int i = 0; i < _comparisonRows.length; i++) {
        final row = _comparisonRows[i];
        final item = await _apiService.addCompareItem(
          sessionId: created.id,
          description: row.description,
          valueA: row.valueA,
          valueB: row.valueB,
          qtyA: row.qtyA,
          qtyB: row.qtyB,
          discountA: row.discountA,
          discountB: row.discountB,
          sequence: i + 1,
        );
        savedItems.add(item);
      }

      final full = CompareSession(
        id: created.id,
        title: created.title,
        mode: created.mode,
        currency: created.currency,
        createdAt: created.createdAt,
        items: savedItems,
      );

      _compareSessions.insert(0, full);
      return full;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to save compare session: $e');
      }
      rethrow;
    } finally {
      _isSavingCompare = false;
      notifyListeners();
    }
  }

  /// Formats the current calculation workspace tape into a text summary.
  String copyTapeSummary() {
    if (_activeMode == CalcMode.compare) {
      final buffer = StringBuffer('=== Compare Summary ===\n');
      for (final row in _comparisonRows) {
        buffer.writeln(
          '${row.description}: Side A = ${_formatNumber(row.finalA)}, Side B = ${_formatNumber(row.finalB)}',
        );
      }
      return buffer.toString();
    } else {
      if (_tapeEntries.isEmpty) {
        return 'Tape total: ${_formatNumber(_runningTotal)}';
      }
      final buffer = StringBuffer('=== Beta Calc Tape Summary ===\n');
      for (int i = 0; i < _tapeEntries.length; i++) {
        final e = _tapeEntries[i];
        final op = e.isBase ? '=' : e.operator;
        final label = (e.label != null && e.label!.isNotEmpty) ? ' (${e.label})' : '';
        buffer.writeln('$op ${_formatNumber(e.value)}$label = ${_formatNumber(e.runningTotal)}');
      }
      buffer.writeln('Total: ${_formatNumber(_runningTotal)}');
      return buffer.toString();
    }
  }

  /// Deletes a comparison session (DELETE /compare/sessions/:id).
  Future<void> deleteCompareSession(String id) async {
    try {
      await _apiService.deleteCompareSession(id);
      _compareSessions.removeWhere((s) => s.id == id);
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to delete compare session $id: $e');
      }
      rethrow;
    }
  }

  /// Clears all compare history (DELETE /compare/history).
  Future<void> clearAllCompareHistory() async {
    try {
      await _apiService.clearCompareHistory();
      _compareSessions.clear();
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CalculatorProvider] Failed to clear compare history: $e');
      }
      rethrow;
    }
  }

  // ==========================================
  // Workspace Interaction: Tape Entry Logic
  // ==========================================

  void enterDigit(String char) {
    if (_currentInput == 'Error') {
      _currentInput = '0';
      _cursorPosition = null;
    }
    var pos = cursorPosition;
    if (char == '.') {
      // Allow decimal point in the active number segment around the cursor
      final sepPattern = RegExp(r'[+\-*/×÷^(,%]');
      final leftPart = _currentInput.substring(0, pos);
      final rightPart = _currentInput.substring(pos);
      final leftSep = leftPart.lastIndexOf(sepPattern);
      final rightSepMatch = sepPattern.firstMatch(rightPart);
      final segStart = leftSep + 1;
      final segEnd = rightSepMatch != null
          ? pos + rightSepMatch.start
          : _currentInput.length;
      final currentSegment = _currentInput.substring(segStart, segEnd);
      if (currentSegment.contains('.')) return;
      if (_currentInput.isEmpty || _currentInput == '0') {
        _currentInput = '0.';
        _cursorPosition = 2;
      } else if (pos == segStart) {
        _currentInput = _currentInput.replaceRange(pos, pos, '0.');
        _cursorPosition = pos + 2;
      } else {
        _currentInput = _currentInput.replaceRange(pos, pos, '.');
        _cursorPosition = pos + 1;
      }
    } else {
      if (_currentInput == '0') {
        _currentInput = char;
        _cursorPosition = char.length;
      } else {
        if (!_isExpression(_currentInput) &&
            _currentInput.replaceAll('.', '').length >= 15) {
          return;
        }
        _currentInput = _currentInput.replaceRange(pos, pos, char);
        _cursorPosition = pos + char.length;
      }
    }
    _hasTypedInput = true;
    _display = _currentInput;
    notifyListeners();
  }

  bool _isExpression(String input) {
    return input.contains('sin') ||
        input.contains('cos') ||
        input.contains('tan') ||
        input.contains('log') ||
        input.contains('ln') ||
        input.contains('^') ||
        input.contains('(') ||
        input.contains(')') ||
        input.contains('π');
  }

  void setOperator(String op) {
    final openParens = '('.allMatches(_currentInput).length;
    final closeParens = ')'.allMatches(_currentInput).length;
    if (openParens > closeParens) {
      final mathOp = op == '×' ? '*' : (op == '÷' ? '/' : op);
      _currentInput += mathOp;
      _hasTypedInput = true;
      _display = _currentInput;
      notifyListeners();
      return;
    }

    if (_hasTypedInput && _currentInput.isNotEmpty && _currentInput != 'Error') {
      commitEntry();
    }
    _pendingOperator = op;
    notifyListeners();
  }

  void commitEntry() {
    if (_currentInput == 'Error') {
      _currentInput = '0';
      _hasTypedInput = false;
      _display = '0';
      notifyListeners();
      return;
    }

    double? value = double.tryParse(_currentInput);
    if (value == null && _isExpression(_currentInput)) {
      value = _evaluateToDouble(_currentInput);
      if (value == null) {
        _currentInput = 'Error';
        _hasTypedInput = false;
        _display = 'Error';
        notifyListeners();
        return;
      }
    }
    if (value == null) return;

    if (!_hasBase) {
      _runningTotal = value;
      _hasBase = true;
      final baseEntry = TapeEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        operator: '=',
        value: value,
        runningTotal: _runningTotal,
        isBase: true,
      );
      _tapeEntries.add(baseEntry);
      _enqueuePersistTapeEntry(baseEntry, sequence: _tapeEntries.length);
      sessionProvider?.logActivity(
        iconName: 'calculate',
        device: 'Current Device',
        module: 'Calculator',
        duration: '150ms',
        status: 'Success',
        description: 'Beta Calc: Set base amount to ${_formatNumber(value)}',
        category: 'Utility',
      );
    } else {
      double newTotal = _runningTotal;
      if (_pendingOperator == '+') {
        newTotal = _runningTotal + value;
      } else if (_pendingOperator == '-') {
        newTotal = _runningTotal - value;
      } else if (_pendingOperator == '×' || _pendingOperator == 'x' || _pendingOperator == '*') {
        newTotal = _runningTotal * value;
      } else if (_pendingOperator == '÷' || _pendingOperator == '/') {
        if (value == 0) {
          _currentInput = '0';
          _hasTypedInput = false;
          _display = '0';
          notifyListeners();
          return;
        }
        newTotal = _runningTotal / value;
      }
      _runningTotal = newTotal;
      final entry = TapeEntry(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        operator: _pendingOperator,
        value: value,
        runningTotal: _runningTotal,
      );
      _tapeEntries.add(entry);
      _enqueuePersistTapeEntry(entry, sequence: _tapeEntries.length);
      sessionProvider?.logActivity(
        iconName: 'calculate',
        device: 'Current Device',
        module: 'Calculator',
        duration: '180ms',
        status: 'Success',
        description:
            'Beta Calc: $_pendingOperator ${_formatNumber(value)} = ${_formatNumber(_runningTotal)}',
        category: 'Utility',
      );
    }

    _history.insert(
      0,
      '$_pendingOperator ${_formatNumber(value)} = ${_formatNumber(_runningTotal)}',
    );

    _currentInput = '0';
    _cursorPosition = null;
    _hasTypedInput = false;
    _pendingOperator = '+';
    _display = '0';
    _equation = '';

    notifyListeners();
  }

  void setBaseFromField() {
    final value = double.tryParse(_setBaseValue);
    if (value == null || value == 0) return;

    _activeBackendSessionId = null;
    _persistenceEpoch++;
    _tapeEntries.clear();
    _runningTotal = value;
    _hasBase = true;
    final baseEntry = TapeEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      operator: '=',
      value: value,
      runningTotal: _runningTotal,
      isBase: true,
    );
    _tapeEntries.add(baseEntry);
    _enqueuePersistTapeEntry(baseEntry, sequence: 1);
    _setBaseValue = '0';
    _currentInput = '0';
    _hasTypedInput = false;
    _pendingOperator = '+';
    notifyListeners();
  }

  void updateSetBaseValue(String val) {
    _setBaseValue = val;
    notifyListeners();
  }

  void clearAll() {
    if (_authProvider?.isAuthenticated != true) {
      saveCurrentToHistory();
    }

    _activeBackendSessionId = null;
    _persistenceEpoch++;
    _tapeEntries.clear();
    _currentInput = '0';
    _cursorPosition = null;
    _hasTypedInput = false;
    _pendingOperator = '+';
    _runningTotal = 0.0;
    _hasBase = false;
    _setBaseValue = '0';
    _display = '0';
    _equation = '';
    _comparisonRows.clear();
    _activeHistorySessionId = null;

    notifyListeners();
  }

  void clear() {
    _currentInput = '0';
    _cursorPosition = null;
    _hasTypedInput = false;
    _display = '0';
    _equation = '';
    notifyListeners();
  }

  void backspace() {
    if (_currentInput == 'Error' || _currentInput == '0') {
      _currentInput = '0';
      _cursorPosition = null;
      _hasTypedInput = false;
    } else {
      final pos = cursorPosition;
      if (pos == 0) {
        return;
      }
      final before = _currentInput.substring(0, pos);
      final after = _currentInput.substring(pos);
      const funcTokens = ['sin(', 'cos(', 'tan(', 'log(', 'ln('];
      bool removedToken = false;
      for (final token in funcTokens) {
        if (before.endsWith(token)) {
          final nextBefore = before.substring(0, before.length - token.length);
          _currentInput = '$nextBefore$after';
          _cursorPosition = nextBefore.length;
          removedToken = true;
          break;
        }
      }
      if (!removedToken) {
        final nextBefore = before.substring(0, before.length - 1);
        _currentInput = '$nextBefore$after';
        _cursorPosition = nextBefore.length;
      }
      if (_currentInput.isEmpty || _currentInput == '-') {
        _currentInput = '0';
        _cursorPosition = null;
        _hasTypedInput = false;
      }
    }
    _display = _currentInput;
    notifyListeners();
  }

  void addLabel(int index, String label) {
    if (index >= 0 && index < _tapeEntries.length) {
      _tapeEntries[index].label = label.isEmpty ? null : label;
      notifyListeners();
    }
  }

  void removeTapeEntry(int index) {
    if (index >= 0 && index < _tapeEntries.length) {
      _tapeEntries.removeAt(index);
      _recalculateRunningTotals();
      notifyListeners();
    }
  }

  void _recalculateRunningTotals() {
    double total = 0.0;
    _hasBase = false;
    for (int i = 0; i < _tapeEntries.length; i++) {
      final entry = _tapeEntries[i];
      if (entry.isBase || entry.operator == '=') {
        total = entry.value;
        _hasBase = true;
      } else if (entry.operator == '+') {
        total += entry.value;
      } else if (entry.operator == '-') {
        total -= entry.value;
      } else if (entry.operator == '×' || entry.operator == 'x') {
        total *= entry.value;
      } else if (entry.operator == '÷' || entry.operator == '/') {
        if (entry.value != 0) total /= entry.value;
      }
      _tapeEntries[i] = TapeEntry(
        id: entry.id,
        operator: entry.operator,
        value: entry.value,
        runningTotal: total,
        label: entry.label,
        isBase: entry.isBase,
        presetTag: entry.presetTag,
      );
    }
    _runningTotal = total;
    if (_tapeEntries.isEmpty) {
      _hasBase = false;
      _runningTotal = 0.0;
    }
  }

  void setMode(CalcMode mode) {
    _activeMode = mode;
    notifyListeners();
  }

  void applyGstPreset(double percentage) {
    if (!_hasBase || _runningTotal == 0) return;
    final gstAmount = _runningTotal * (percentage / 100.0);
    _runningTotal += gstAmount;
    final gstEntry = TapeEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      operator: '+',
      value: gstAmount,
      runningTotal: _runningTotal,
      presetTag: '${percentage.toInt()}% GST',
    );
    _tapeEntries.add(gstEntry);
    _enqueuePersistTapeEntry(gstEntry, sequence: _tapeEntries.length);
    notifyListeners();
  }

  void applyDiscountPreset(double percentage) {
    if (!_hasBase || _runningTotal == 0) return;
    final discountAmount = _runningTotal * (percentage / 100.0);
    _runningTotal -= discountAmount;
    final discountEntry = TapeEntry(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      operator: '-',
      value: discountAmount,
      runningTotal: _runningTotal,
      presetTag: '${percentage.toInt()}% Discount',
    );
    _tapeEntries.add(discountEntry);
    _enqueuePersistTapeEntry(discountEntry, sequence: _tapeEntries.length);
    notifyListeners();
  }

  void toggleCurrency() {
    _currencyType = _currencyType == CurrencyType.inr
        ? CurrencyType.usd
        : CurrencyType.inr;
    notifyListeners();
  }

  void setCurrency(CurrencyType type) {
    _currencyType = type;
    notifyListeners();
  }

  double getTotalInCurrency() {
    if (_currencyType == CurrencyType.usd) {
      return _runningTotal / _simulatedUsdRate;
    }
    return _runningTotal;
  }

  String getCurrencySymbol() {
    return _currencyType == CurrencyType.usd ? '\$' : '₹';
  }

  String getFormattedTotal() {
    final total = getTotalInCurrency();
    return '${getCurrencySymbol()}${_formatNumber(total)}';
  }

  void addComparisonSide() {
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    for (int i = 0; i < letters.length; i++) {
      final letter = letters[i];
      if (!_comparisonSides.contains(letter)) {
        _comparisonSides.add(letter);
        notifyListeners();
        return;
      }
    }
  }

  void removeComparisonSide(String sideKey) {
    if (_comparisonSides.length <= 2) return; // Keep minimum 2 sides
    _comparisonSides.remove(sideKey);
    for (final row in _comparisonRows) {
      row.removeSide(sideKey);
    }
    notifyListeners();
  }

  void clearComparisonRows() {
    _comparisonRows.clear();
    notifyListeners();
  }

  void addComparisonRow() {
    _comparisonRows.add(ComparisonRow());
    notifyListeners();
  }

  void updateComparisonRow(
    int index, {
    String? description,
    double? valueA,
    double? valueB,
    double? qtyA,
    double? qtyB,
    double? discountA,
    double? discountB,
    Map<String, double?>? sideValues,
    Map<String, double>? sideQtys,
    Map<String, double>? sideDiscounts,
  }) {
    if (index >= 0 && index < _comparisonRows.length) {
      final row = _comparisonRows[index];
      if (description != null) row.description = description;
      if (valueA != null) row.valueA = valueA;
      if (valueB != null) row.valueB = valueB;
      if (qtyA != null) row.qtyA = qtyA;
      if (qtyB != null) row.qtyB = qtyB;
      if (discountA != null) row.discountA = discountA;
      if (discountB != null) row.discountB = discountB;
      if (sideValues != null) {
        sideValues.forEach((side, val) => row.setValue(side, val));
      }
      if (sideQtys != null) {
        sideQtys.forEach((side, q) => row.setQty(side, q));
      }
      if (sideDiscounts != null) {
        sideDiscounts.forEach((side, d) => row.setDiscount(side, d));
      }
      notifyListeners();
    }
  }

  void removeComparisonRow(int index) {
    if (index >= 0 && index < _comparisonRows.length) {
      _comparisonRows.removeAt(index);
      notifyListeners();
    }
  }

  void toggleScientific() {
    _showScientific = !_showScientific;
    notifyListeners();
  }

  /// Commits a computed numeric value from Scientific/Programmer/Date/BMI/Converter modes
  /// directly into the running tape and total.
  void commitComputedValue(double value) {
    if (value.isNaN || value.isInfinite) return;
    _currentInput = _formatNumber(value);
    _hasTypedInput = true;
    _display = _currentInput;
    commitEntry();
  }

  void append(String char) {
    if (_currentInput == 'Error') {
      _currentInput = '0';
      _hasTypedInput = false;
    }

    if (['sin', 'cos', 'tan', 'log', 'ln'].contains(char)) {
      if (_currentInput == '0') {
        _currentInput = '$char(';
      } else {
        _currentInput += '$char(';
      }
    } else if (char == 'π') {
      if (_currentInput == '0') {
        _currentInput = 'π';
      } else {
        _currentInput += 'π';
      }
    } else if (char == 'e') {
      if (_currentInput == '0') {
        _currentInput = 'e';
      } else {
        _currentInput += 'e';
      }
    } else if (char == '^' || char == '(' || char == ')') {
      if (_currentInput == '0' && char == '(') {
        _currentInput = '(';
      } else if (_currentInput == '0' && char != '(') {
        return;
      } else {
        _currentInput += char;
      }
    } else {
      enterDigit(char);
      return;
    }
    _hasTypedInput = true;
    _display = _currentInput;
    notifyListeners();
  }

  void calculate() {
    if (_isExpression(_currentInput)) {
      final res = _evaluateToDouble(_currentInput);
      if (res != null) {
        _currentInput = _formatNumber(res);
        _hasTypedInput = true;
        commitEntry();
      } else {
        _currentInput = 'Error';
        _hasTypedInput = false;
        _display = 'Error';
        notifyListeners();
      }
    } else if (_hasTypedInput || !_hasBase) {
      commitEntry();
    }
  }

  // --- Local In-Memory History (Beta Calc) ---
  void saveCurrentToHistory() {
    final sessionId =
        _activeHistorySessionId ?? DateTime.now().millisecondsSinceEpoch.toString();
    HistorySection? newSection;
    if (_activeMode == CalcMode.compare) {
      if (_comparisonRows.isEmpty) return;
      newSection = HistorySection(
        id: sessionId,
        timestamp: DateTime.now(),
        comparisonRows: List.from(_comparisonRows),
        type: CalculationType.comparison,
        totalValue: _comparisonRows.fold(
          0.0,
          (sum, row) => sum + row.finalA + row.finalB,
        ),
      );
    } else {
      if (_tapeEntries.isEmpty) return;
      newSection = HistorySection(
        id: sessionId,
        timestamp: DateTime.now(),
        tapeEntries: List.from(_tapeEntries),
        type: CalculationType.tape,
        totalValue: _runningTotal,
      );
    }

    final existingIdx =
        _historySections.indexWhere((s) => s.id == sessionId);
    if (existingIdx != -1) {
      _historySections.removeAt(existingIdx);
      _historySections.insert(0, newSection);
      _activeHistorySessionId = sessionId;
      notifyListeners();
      return;
    }

    if (_historySections.isNotEmpty) {
      final last = _historySections.first;
      if (last.type == newSection.type &&
          last.totalValue == newSection.totalValue &&
          (last.tapeEntries?.length ?? last.comparisonRows?.length ?? 0) ==
              (newSection.tapeEntries?.length ??
                  newSection.comparisonRows?.length ??
                  0)) {
        return;
      }
    }

    _activeHistorySessionId = sessionId;
    _historySections.insert(0, newSection);
    notifyListeners();
  }

  void restoreHistorySection(String id) {
    final section = _historySections.firstWhere((s) => s.id == id);
    _activeHistorySessionId = id;
    if (section.type == CalculationType.comparison) {
      _comparisonRows.clear();
      _comparisonRows.addAll(List.from(section.comparisonRows!));
      _activeMode = CalcMode.compare;
    } else {
      _tapeEntries.clear();
      _tapeEntries.addAll(List.from(section.tapeEntries!));
      _runningTotal = section.totalValue;
      _hasBase = true;
      _activeMode = CalcMode.gst;
    }
    notifyListeners();
  }

  void deleteHistorySection(String id) {
    _historySections.removeWhere((s) => s.id == id);
    final isBackendSession =
        _sessions.any((s) => s.id == id) || _allSessions.any((s) => s.id == id);
    if (isBackendSession) {
      deleteSession(id).catchError((e) {
        if (kDebugMode) {
          debugPrint('[CalculatorProvider] deleteHistorySection backend delete failed for $id: $e');
        }
      });
    }
    notifyListeners();
  }

  String copySectionSummary(String id) {
    final section = _historySections.firstWhere((s) => s.id == id);
    final buffer = StringBuffer();
    buffer.writeln('# BETA CALC LOG — ${section.timestamp}');
    buffer.writeln(
      'Type: ${section.type == CalculationType.comparison ? "Comparison" : "Calculation"}',
    );
    buffer.writeln(
      'Total: ${getCurrencySymbol()}${section.totalValue.toStringAsFixed(2)}',
    );
    buffer.writeln('------------------------');

    if (section.type == CalculationType.comparison) {
      for (var row in section.comparisonRows!) {
        buffer.writeln(
          '${row.description}: ${getCurrencySymbol()}${row.finalA.toStringAsFixed(2)} vs ${getCurrencySymbol()}${row.finalB.toStringAsFixed(2)}',
        );
      }
    } else {
      for (var entry in section.tapeEntries!) {
        final prefix = entry.isBase ? 'BASE' : entry.operator;
        buffer.writeln(
          '$prefix ${entry.value.toStringAsFixed(2)} → ${getCurrencySymbol()}${entry.runningTotal.toStringAsFixed(2)}',
        );
      }
    }
    return buffer.toString();
  }

  // --- Helper Math Parser ---
  double? _evaluateToDouble(String expr) {
    try {
      final parser = _CalcExpressionParser(
        expr.replaceAll('×', '*').replaceAll('÷', '/').replaceAll(' ', ''),
      );
      final value = parser.parse();
      if (value.isNaN || value.isInfinite) return null;
      return value.abs() < 1e-12 ? 0.0 : value;
    } catch (_) {
      return null;
    }
  }

  String _formatNumber(double val) {
    if (val.isNaN || val.isInfinite) return 'Error';
    final normalized = val.abs() < 1e-12 ? 0.0 : val;
    if ((normalized - normalized.roundToDouble()).abs() < 1e-9 &&
        normalized.abs() < 1e15) {
      return normalized.round().toString();
    }
    final fixed = normalized.toStringAsFixed(6);
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  String _resolveErrorMessage(Object error) {
    if (error is ApiException) {
      return error.message;
    }
    return error.toString();
  }
}

class _CalcExpressionParser {
  final String _input;
  int _pos = 0;

  _CalcExpressionParser(this._input);

  double parse() {
    if (_input.isEmpty) throw const FormatException('Empty expression');
    final result = _parseExpr();
    if (_pos < _input.length) {
      throw FormatException('Unexpected token at $_pos');
    }
    return result;
  }

  double _parseExpr() {
    double left = _parseTerm();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '+') {
        _pos++;
        left += _parseTerm();
      } else if (ch == '-') {
        _pos++;
        left -= _parseTerm();
      } else {
        break;
      }
    }
    return left;
  }

  double _parseTerm() {
    double left = _parseFactor();
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch == '*') {
        _pos++;
        left *= _parseFactor();
      } else if (ch == '/') {
        _pos++;
        final right = _parseFactor();
        if (right == 0) throw const FormatException('Division by zero');
        left /= right;
      } else if (_startsImplicitMultiply()) {
        left *= _parseFactor();
      } else {
        break;
      }
    }
    return left;
  }

  bool _startsImplicitMultiply() {
    if (_pos >= _input.length) return false;
    final ch = _input[_pos];
    return ch == '(' || ch == 'π' || RegExp(r'[a-zA-Z]').hasMatch(ch);
  }

  double _parseFactor() {
    if (_pos < _input.length) {
      if (_input[_pos] == '+') {
        _pos++;
        return _parseFactor();
      }
      if (_input[_pos] == '-') {
        _pos++;
        return -_parseFactor();
      }
    }
    return _parsePower();
  }

  double _parsePower() {
    final base = _parsePrimary();
    if (_pos < _input.length && _input[_pos] == '^') {
      _pos++;
      final exp = _parseFactor();
      return pow(base, exp).toDouble();
    }
    return base;
  }

  double _parsePrimary() {
    if (_pos >= _input.length) throw const FormatException('Unexpected end');

    if (_input[_pos] == '(') {
      _pos++;
      final val = _parseExpr();
      if (_pos < _input.length && _input[_pos] == ')') {
        _pos++;
      }
      return val;
    }

    if (_input[_pos] == 'π') {
      _pos++;
      return pi;
    }

    if (RegExp(r'[a-zA-Z]').hasMatch(_input[_pos])) {
      final start = _pos;
      while (_pos < _input.length &&
          RegExp(r'[a-zA-Z]').hasMatch(_input[_pos])) {
        _pos++;
      }
      final name = _input.substring(start, _pos);
      if (name == 'e') return e;

      if (_pos < _input.length && _input[_pos] == '(') {
        _pos++;
        final arg = _parseExpr();
        if (_pos < _input.length && _input[_pos] == ')') {
          _pos++;
        }
        switch (name) {
          case 'sin':
            return sin(arg * pi / 180.0);
          case 'cos':
            return cos(arg * pi / 180.0);
          case 'tan':
            return tan(arg * pi / 180.0);
          case 'log':
            if (arg <= 0) throw const FormatException('Invalid log domain');
            return log(arg) / ln10;
          case 'ln':
            if (arg <= 0) throw const FormatException('Invalid ln domain');
            return log(arg);
          default:
            throw FormatException('Unknown function: $name');
        }
      }
      throw FormatException('Expected ( after $name');
    }

    final start = _pos;
    bool hasDot = false;
    while (_pos < _input.length) {
      final ch = _input[_pos];
      if (ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57) {
        _pos++;
      } else if (ch == '.' && !hasDot) {
        hasDot = true;
        _pos++;
      } else if ((ch == 'e' || ch == 'E') && _pos > start) {
        _pos++;
        if (_pos < _input.length &&
            (_input[_pos] == '+' || _input[_pos] == '-')) {
          _pos++;
        }
      } else {
        break;
      }
    }
    if (_pos == start) {
      throw FormatException('Expected number at $_pos');
    }
    return double.parse(_input.substring(start, _pos));
  }
}
