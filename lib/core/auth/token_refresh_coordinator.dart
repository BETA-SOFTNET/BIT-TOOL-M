import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api/api_config.dart';
import '../../features/manage_account/core/network/token_service.dart';
import 'auth_storage.dart';

enum TokenRefreshOutcome {
  refreshed,
  revoked,
  transientFailure,
}

class TokenRefreshResult {
  final TokenRefreshOutcome outcome;
  final String? accessToken;
  final String? refreshToken;
  final String? errorMessage;
  final int? statusCode;

  const TokenRefreshResult._({
    required this.outcome,
    this.accessToken,
    this.refreshToken,
    this.errorMessage,
    this.statusCode,
  });

  const TokenRefreshResult.refreshed({
    required String accessToken,
    String? refreshToken,
  }) : this._(
          outcome: TokenRefreshOutcome.refreshed,
          accessToken: accessToken,
          refreshToken: refreshToken,
        );

  const TokenRefreshResult.revoked({
    String? errorMessage,
    int? statusCode,
  }) : this._(
          outcome: TokenRefreshOutcome.revoked,
          errorMessage: errorMessage ?? 'Session revoked. Please sign in again.',
          statusCode: statusCode,
        );

  const TokenRefreshResult.transientFailure({
    String? errorMessage,
    int? statusCode,
  }) : this._(
          outcome: TokenRefreshOutcome.transientFailure,
          errorMessage: errorMessage ?? 'Unable to refresh session right now.',
          statusCode: statusCode,
        );

  bool get isRefreshed => outcome == TokenRefreshOutcome.refreshed;
  bool get isRevoked => outcome == TokenRefreshOutcome.revoked;
  bool get isTransientFailure => outcome == TokenRefreshOutcome.transientFailure;
}

typedef RefreshTokenReader = Future<String?> Function();
typedef AccountKeyReader = Future<String?> Function();
typedef TokensSaver = Future<void> Function({
  required String accessToken,
  String? refreshToken,
});

/// Single-flight silent token refresh coordinator keyed by active account.
/// Ensures concurrent 401 responses share a single refresh request and never
/// wipe tokens on transient network/5xx errors or missing refresh tokens.
class TokenRefreshCoordinator {
  static final TokenRefreshCoordinator instance = TokenRefreshCoordinator();

  final http.Client? _httpClient;
  final RefreshTokenReader _readRefreshToken;
  final AccountKeyReader _readAccountKey;
  final TokensSaver _saveTokens;
  final Future<void> Function()? _onSessionRevoked;

  final Map<String, Future<TokenRefreshResult>> _inFlightByAccount = {};

  TokenRefreshCoordinator({
    this._httpClient,
    RefreshTokenReader? readRefreshToken,
    AccountKeyReader? readAccountKey,
    TokensSaver? saveTokens,
    this._onSessionRevoked,
  })  : _readRefreshToken = readRefreshToken ?? TokenService.getRefreshToken,
        _readAccountKey = readAccountKey ?? _defaultReadAccountKey,
        _saveTokens = saveTokens ?? _defaultSaveTokens;

  static Future<String?> _defaultReadAccountKey() async {
    try {
      final email = await TokenService.getUserEmail();
      if (email != null && email.trim().isNotEmpty) {
        return email.trim().toLowerCase();
      }
    } catch (_) {}
    return 'active_account';
  }

  static Future<void> _defaultSaveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    final authStorage = AuthStorage();
    await authStorage.saveToken(accessToken);
    try {
      final existingRefresh =
          refreshToken ?? await TokenService.getRefreshToken() ?? '';
      await TokenService.saveTokens(
        accessToken: accessToken,
        refreshToken: existingRefresh,
      );
      final email = await TokenService.getUserEmail();
      if (email != null && email.trim().isNotEmpty) {
        final name = await TokenService.getUserName() ?? email.split('@').first;
        await TokenService.saveAccountToRegistry(
          email: email,
          name: name,
          accessToken: accessToken,
          refreshToken: existingRefresh,
        );
      }
    } catch (_) {}
  }

  /// Checks whether a JWT access token is expired or within [leeway] of expiry.
  /// Returns false for non-JWT tokens or tokens without an `exp` claim.
  static bool isTokenExpiringSoon(
    String token, {
    Duration leeway = const Duration(seconds: 30),
  }) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payloadJson = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(payloadJson);
      if (payload is! Map) return false;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        exp.toInt() * 1000,
        isUtc: true,
      );
      return DateTime.now().toUtc().add(leeway).isAfter(expiry);
    } catch (_) {
      return false;
    }
  }

  /// Performs a single-flight token refresh for the active account.
  /// Concurrent callers for the same account key share the same in-flight Future.
  Future<TokenRefreshResult> refresh({String? accountKey}) async {
    final resolvedKey = (accountKey != null && accountKey.trim().isNotEmpty)
        ? accountKey.trim().toLowerCase()
        : (await _readAccountKey() ?? 'active_account');

    final existing = _inFlightByAccount[resolvedKey];
    if (existing != null) {
      if (kDebugMode) {
        debugPrint(
          '[TokenRefresh] Joining existing in-flight refresh for account: $resolvedKey',
        );
      }
      return existing;
    }

    final future = _executeRefresh(resolvedKey);
    _inFlightByAccount[resolvedKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightByAccount[resolvedKey], future)) {
        _inFlightByAccount.remove(resolvedKey);
      }
    }
  }

  Future<TokenRefreshResult> _executeRefresh(String accountKey) async {
    String? refreshToken;
    try {
      refreshToken = await _readRefreshToken();
    } catch (_) {
      refreshToken = null;
    }

    if (refreshToken == null || refreshToken.trim().isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '[TokenRefresh] No refresh token available for $accountKey; skipping network refresh without wiping session.',
        );
      }
      return const TokenRefreshResult.transientFailure(
        errorMessage: 'Session expired. Please retry or sign in again.',
      );
    }

    final client = _httpClient ?? http.Client();
    final ownsClient = _httpClient == null;
    final refreshUri = ApiConfig.buildAuthUri('/api/auth/refresh');

    if (kDebugMode) {
      debugPrint(
        '[TokenRefresh] Refreshing access token for $accountKey via POST $refreshUri',
      );
    }

    try {
      final response = await client
          .post(
            refreshUri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refreshToken': refreshToken.trim()}),
          )
          .timeout(ApiConfig.requestTimeout);

      final bodyString = utf8.decode(response.bodyBytes);
      dynamic decoded;
      if (bodyString.trim().isNotEmpty) {
        try {
          decoded = jsonDecode(bodyString);
        } catch (_) {}
      }

      if (response.statusCode == 200) {
        final map = decoded is Map<String, dynamic>
            ? (decoded['data'] as Map<String, dynamic>? ?? decoded)
            : <String, dynamic>{};
        final newAccess = map['accessToken']?.toString().trim() ??
            map['token']?.toString().trim() ??
            '';
        final newRefresh =
            map['refreshToken']?.toString().trim() ?? refreshToken.trim();

        if (newAccess.isNotEmpty) {
          await _saveTokens(
            accessToken: newAccess,
            refreshToken: newRefresh,
          );
          if (kDebugMode) {
            debugPrint(
              '[TokenRefresh] Silent refresh succeeded for $accountKey.',
            );
          }
          return TokenRefreshResult.refreshed(
            accessToken: newAccess,
            refreshToken: newRefresh,
          );
        }
        return const TokenRefreshResult.transientFailure(
          errorMessage: 'Refresh response did not include an access token.',
        );
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        final msg = decoded is Map<String, dynamic>
            ? (decoded['message']?.toString() ??
                'Session revoked. Please sign in again.')
            : 'Session revoked. Please sign in again.';
        if (kDebugMode) {
          debugPrint(
            '[TokenRefresh] Refresh explicitly rejected (${response.statusCode}) for $accountKey: $msg',
          );
        }
        if (_onSessionRevoked != null) {
          await _onSessionRevoked();
        }
        return TokenRefreshResult.revoked(
          errorMessage: msg,
          statusCode: response.statusCode,
        );
      }

      if (kDebugMode) {
        debugPrint(
          '[TokenRefresh] Non-auth failure (${response.statusCode}) during refresh; keeping session intact.',
        );
      }
      return TokenRefreshResult.transientFailure(
        errorMessage: 'Unable to reach auth service (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    } on TimeoutException {
      return const TokenRefreshResult.transientFailure(
        errorMessage: 'Session refresh timed out. Please try again.',
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[TokenRefresh] Network/transient error during refresh; keeping session intact: $e',
        );
      }
      return const TokenRefreshResult.transientFailure(
        errorMessage: 'Unable to connect right now. Please try again.',
      );
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }
}
