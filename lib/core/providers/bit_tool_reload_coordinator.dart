import 'dart:async';
import 'package:flutter/foundation.dart';

class ReloadCancelToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

@immutable
class ReloadModuleResult {
  final String module;
  final bool succeeded;
  final Object? error;

  const ReloadModuleResult({
    required this.module,
    required this.succeeded,
    this.error,
  });
}

@immutable
class BitToolReloadResult {
  final String accountKey;
  final int generation;
  final bool cancelled;
  final List<ReloadModuleResult> moduleResults;

  const BitToolReloadResult({
    required this.accountKey,
    required this.generation,
    required this.cancelled,
    required this.moduleResults,
  });

  bool get hasFailures => moduleResults.any((r) => !r.succeeded);
}

typedef ReloadTask = Future<void> Function();

/// Coordinated full-app reload controller for Bit Tool.
/// - Coalesces concurrent pull-to-refresh calls for the active account.
/// - Guards against stale responses across account switches via [reloadGeneration]
///   and [ReloadCancelToken].
/// - Isolates per-module failures so one failing module never blocks others.
class BitToolReloadCoordinator extends ChangeNotifier {
  Future<BitToolReloadResult>? _inFlightReload;
  String? _inFlightAccountKey;
  int _reloadGeneration = 0;
  ReloadCancelToken? _activeCancelToken;
  bool _isReloading = false;
  bool _isBlinking = false;

  bool get isReloading => _isReloading;
  bool get isBlinking => _isBlinking;
  int get reloadGeneration => _reloadGeneration;

  /// Triggers a coordinated reload across all provided [moduleTasks] for [accountKey].
  Future<BitToolReloadResult> reloadAll({
    required String accountKey,
    required Map<String, ReloadTask> moduleTasks,
    bool force = true,
  }) {
    final normalizedKey = accountKey.trim().toLowerCase();

    // Coalesce concurrent pulls for the same active account.
    if (_inFlightReload != null && _inFlightAccountKey == normalizedKey) {
      return _inFlightReload!;
    }

    // Account switched mid-reload: cancel prior generation.
    _activeCancelToken?.cancel();
    final cancelToken = ReloadCancelToken();
    _activeCancelToken = cancelToken;
    final generation = ++_reloadGeneration;

    _inFlightAccountKey = normalizedKey;
    final future = _executeReload(
      accountKey: normalizedKey,
      generation: generation,
      cancelToken: cancelToken,
      moduleTasks: moduleTasks,
    );
    _inFlightReload = future;
    return future;
  }

  /// Cancels any active reload (e.g., when switching accounts).
  void invalidateForAccountSwitch() {
    _activeCancelToken?.cancel();
    _reloadGeneration++;
    _inFlightReload = null;
    _inFlightAccountKey = null;
    if (_isReloading || _isBlinking) {
      _isReloading = false;
      _isBlinking = false;
      notifyListeners();
    }
  }

  Future<BitToolReloadResult> _executeReload({
    required String accountKey,
    required int generation,
    required ReloadCancelToken cancelToken,
    required Map<String, ReloadTask> moduleTasks,
  }) async {
    _isReloading = true;
    _isBlinking = true;
    notifyListeners();

    // Brief subtle blink dip (~130ms) while keeping existing content visible.
    Timer(const Duration(milliseconds: 130), () {
      if (generation == _reloadGeneration && !cancelToken.isCancelled && _isBlinking) {
        _isBlinking = false;
        notifyListeners();
      }
    });

    final results = <ReloadModuleResult>[];

    try {
      await Future.wait(
        moduleTasks.entries.map((entry) async {
          try {
            await entry.value();
            results.add(ReloadModuleResult(module: entry.key, succeeded: true));
          } catch (e) {
            if (kDebugMode) {
              debugPrint(
                '[BitToolReload] Module "${entry.key}" failed cleanly: $e',
              );
            }
            results.add(
              ReloadModuleResult(
                module: entry.key,
                succeeded: false,
                error: e,
              ),
            );
          }
        }),
      );
    } finally {
      final isStale =
          cancelToken.isCancelled || generation != _reloadGeneration;
      if (!isStale) {
        _isReloading = false;
        _isBlinking = false;
        _inFlightReload = null;
        _inFlightAccountKey = null;
        notifyListeners();
      }
    }

    final cancelled =
        cancelToken.isCancelled || generation != _reloadGeneration;
    return BitToolReloadResult(
      accountKey: accountKey,
      generation: generation,
      cancelled: cancelled,
      moduleResults: List.unmodifiable(results),
    );
  }
}
