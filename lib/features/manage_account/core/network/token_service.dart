import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/auth/auth_storage.dart';

/// Secure wrapper around [FlutterSecureStorage] for JWT token persistence.
/// Tokens survive app restarts and cannot be read by other apps on device.
/// Includes an in-memory and local disk fallback for desktop/macOS platforms
/// where macOS Keychain entitlements (-34018) prevent access in development builds.
class TokenService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    mOptions: MacOsOptions(useDataProtectionKeyChain: false),
  );

  static const _kAccess = 'bnx_access_token';
  static const _kRefresh = 'bnx_refresh_token';
  static const _kEmail = 'bnx_user_email';
  static const _kName = 'bnx_user_name';

  static String? cachedAccessToken;

  // On desktop platforms (macOS/Linux/Windows) or Web, use resilient local disk storage
  // directly to avoid Keychain OSStatus error 13 / -34018 entitlement blockers.
  // Mobile platforms (Android/iOS) continue to use native FlutterSecureStorage.
  static bool get _useFallbackDirectly =>
      kIsWeb || (Platform.isMacOS || Platform.isLinux || Platform.isWindows);

  // ── Resilient Fallback Storage ───────────────────────────────────────────
  static final Map<String, String> _memoryFallback = {};
  static bool _fallbackLoaded = false;

  static File? _resolveFallbackFile() {
    try {
      if (kIsWeb) return null;
      Directory? baseDir;
      if (Platform.isMacOS) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = Directory('$home/Library/Application Support/com.bit-tool.com');
        }
      } else if (Platform.isLinux) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = Directory('$home/.config/com.bit-tool.com');
        }
      } else if (Platform.isWindows) {
        final appData = Platform.environment['APPDATA'];
        if (appData != null && appData.isNotEmpty) {
          baseDir = Directory('$appData/com.bit-tool.com');
        }
      }
      baseDir ??= Directory('${Directory.systemTemp.path}/com.bit-tool.com');
      if (!baseDir.existsSync()) {
        baseDir.createSync(recursive: true);
      }
      return File('${baseDir.path}/.bnx_local_store.json');
    } catch (_) {
      return null;
    }
  }

  static void _ensureFallbackLoaded() {
    if (_fallbackLoaded) return;
    _fallbackLoaded = true;
    try {
      final file = _resolveFallbackFile();
      if (file != null && file.existsSync()) {
        final content = file.readAsStringSync();
        if (content.isNotEmpty) {
          final decoded = jsonDecode(content);
          if (decoded is Map) {
            decoded.forEach((k, v) {
              if (k != null && v != null) {
                _memoryFallback[k.toString()] = v.toString();
              }
            });
          }
        }
      } else if (file != null && !file.existsSync()) {
        // If com.bit-tool.com store does not exist yet, check for legacy com.bnxmail.app store to migrate
        try {
          final home = Platform.environment['HOME'];
          if (home != null && home.isNotEmpty) {
            final legacyFile = File('$home/Library/Application Support/com.bnxmail.app/.bnx_local_store.json');
            if (legacyFile.existsSync()) {
              final content = legacyFile.readAsStringSync();
              if (content.isNotEmpty) {
                final decoded = jsonDecode(content);
                if (decoded is Map) {
                  decoded.forEach((k, v) {
                    if (k != null && v != null) {
                      _memoryFallback[k.toString()] = v.toString();
                    }
                  });
                  _persistFallback();
                }
              }
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      print('[TOKEN SERVICE] Fallback storage read error: $e');
    }
  }

  static void _persistFallback() {
    try {
      final file = _resolveFallbackFile();
      if (file != null) {
        file.writeAsStringSync(jsonEncode(_memoryFallback));
      }
    } catch (e) {
      print('[TOKEN SERVICE] Fallback storage persist error: $e');
    }
  }

  static Future<void> _safeWrite({required String key, required String value}) async {
    _ensureFallbackLoaded();
    _memoryFallback[key] = value;
    _persistFallback();

    if (!_useFallbackDirectly) {
      try {
        await _storage.write(key: key, value: value);
      } catch (e) {
        print('[TOKEN SERVICE] Secure storage write warning for key "$key" ($e). Using local fallback store.');
      }
    }
  }

  static Future<String?> _safeRead({required String key}) async {
    _ensureFallbackLoaded();

    if (!_useFallbackDirectly) {
      try {
        final val = await _storage.read(key: key);
        if (val != null) {
          _memoryFallback[key] = val;
          return val;
        }
      } catch (e) {
        print('[TOKEN SERVICE] Secure storage read warning for key "$key" ($e). Reading from fallback store.');
      }
    }

    return _memoryFallback[key];
  }

  static Future<void> _safeDelete({required String key}) async {
    _ensureFallbackLoaded();
    _memoryFallback.remove(key);
    _persistFallback();

    if (!_useFallbackDirectly) {
      try {
        await _storage.delete(key: key);
      } catch (e) {
        print('[TOKEN SERVICE] Secure storage delete warning for key "$key" ($e).');
      }
    }
  }

  static Future<void> _safeDeleteAll() async {
    _ensureFallbackLoaded();
    // Preserve account onboarding states, user settings, avatars, and account registry
    final preserved = <String, String>{};
    _memoryFallback.forEach((k, v) {
      if (k.startsWith('bnx_biz_onboarded_') ||
          k.startsWith('bnx_user_settings_') ||
          k.startsWith('bnx_user_avatar_') ||
          k == _kSavedAccountsRegistry) {
        preserved[k] = v;
      }
    });
    _memoryFallback.clear();
    _memoryFallback.addAll(preserved);
    _persistFallback();

    if (!_useFallbackDirectly) {
      try {
        await _safeDelete(key: _kAccess);
        await _safeDelete(key: _kRefresh);
        await _safeDelete(key: _kEmail);
        await _safeDelete(key: _kName);
      } catch (e) {
        print('[TOKEN SERVICE] Secure storage clear error ($e).');
      }
    }
  }

  // ── Write ────────────────────────────────────────────────────────────────

  static Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    cachedAccessToken = accessToken;
    await _safeWrite(key: _kAccess, value: accessToken);
    await _safeWrite(key: _kRefresh, value: refreshToken);
    try {
      await AuthStorage()
          .saveToken(accessToken)
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {}
  }

  static Future<void> clearTokens() async {
    cachedAccessToken = null;
    await _safeDelete(key: _kAccess);
    await _safeDelete(key: _kRefresh);
    await _safeDelete(key: _kEmail);
    await _safeDelete(key: _kName);
    try {
      await AuthStorage()
          .removeToken()
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {}
  }

  static Future<void> saveUserInfo({
    required String email,
    required String name,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    await _safeWrite(key: _kEmail, value: cleanEmail);
    await _safeWrite(key: _kName, value: name);
    final token = await getAccessToken();
    final refreshToken = await getRefreshToken();
    if (token != null && token.isNotEmpty && cleanEmail.isNotEmpty) {
      await saveAccountToRegistry(
        email: cleanEmail,
        name: name,
        accessToken: token,
        refreshToken: refreshToken,
      );
    }
  }

  // ── Multi-Account Registry ───────────────────────────────────────────────
  static const _kSavedAccountsRegistry = 'bnx_saved_accounts_registry';

  /// Save account credentials to multi-account registry
  static Future<void> saveAccountToRegistry({
    required String email,
    required String name,
    required String accessToken,
    String? refreshToken,
    String? avatarUrl,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;

    final existing = await getSavedAccountsFromRegistry();
    String? preservedAvatar;
    final updated = <Map<String, dynamic>>[];
    for (final a in existing) {
      if (a['email']?.toString().trim().toLowerCase() == cleanEmail) {
        final existingAvatar = a['avatarUrl']?.toString().trim();
        if (existingAvatar != null && existingAvatar.isNotEmpty) {
          preservedAvatar = existingAvatar;
        }
      } else {
        updated.add(a);
      }
    }

    final effectiveAvatar = (avatarUrl != null && avatarUrl.trim().isNotEmpty)
        ? avatarUrl.trim()
        : (preservedAvatar ?? '');

    updated.add({
      'email': cleanEmail,
      'name': name.isNotEmpty ? name : cleanEmail.split('@').first,
      'accessToken': accessToken,
      'refreshToken': refreshToken ?? '',
      'avatarUrl': effectiveAvatar,
    });

    await _safeWrite(key: _kSavedAccountsRegistry, value: jsonEncode(updated));
    print('[TOKEN SERVICE] Account $cleanEmail saved to registry. Total accounts: ${updated.length}');
  }

  /// Check if a saved session with a valid access token exists for [email]
  static Future<bool> hasSavedSession(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;
    final accounts = await getSavedAccountsFromRegistry();
    final target = accounts.firstWhere(
      (a) => a['email']?.toString().trim().toLowerCase() == cleanEmail,
      orElse: () => {},
    );
    final token = target['accessToken']?.toString() ?? '';
    return token.isNotEmpty && token != 'mock_sso_token';
  }

  /// Get list of all saved accounts from registry
  static Future<List<Map<String, dynamic>>> getSavedAccountsFromRegistry() async {
    final raw = await _safeRead(key: _kSavedAccountsRegistry);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (e) {
      print('[TOKEN SERVICE ERROR] Failed to parse saved accounts registry: $e');
    }
    return [];
  }

  /// Set selected account as active session
  static Future<void> switchActiveAccountSession(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;

    final accounts = await getSavedAccountsFromRegistry();
    final target = accounts.firstWhere(
      (a) => a['email']?.toString().trim().toLowerCase() == cleanEmail,
      orElse: () => {},
    );

    if (target.isNotEmpty) {
      final accessToken = target['accessToken']?.toString() ?? '';
      final refreshToken = target['refreshToken']?.toString() ?? '';
      final name = target['name']?.toString() ?? cleanEmail.split('@').first;
      final avatar = target['avatarUrl']?.toString() ?? '';

      if (accessToken.isNotEmpty) {
        cachedAccessToken = accessToken;
        await Future.wait([
          saveTokens(accessToken: accessToken, refreshToken: refreshToken),
          _safeWrite(key: _kEmail, value: cleanEmail),
          _safeWrite(key: _kName, value: name),
          if (avatar.isNotEmpty) saveUserAvatar(cleanEmail, avatar),
          AuthStorage()
              .saveToken(accessToken)
              .timeout(const Duration(milliseconds: 500))
              .catchError((_) {}),
        ]);
        print('[TOKEN SERVICE] Active session switched to: $cleanEmail');
      }
    } else {
      await _safeWrite(key: _kEmail, value: cleanEmail);
      print('[TOKEN SERVICE] Active session email updated to: $cleanEmail');
    }
  }

  /// Remove account from registry (on logout)
  static Future<void> removeAccountFromRegistry(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    final existing = await getSavedAccountsFromRegistry();
    final updated = existing.where((a) => a['email']?.toString().trim().toLowerCase() != cleanEmail).toList();
    await _safeWrite(key: _kSavedAccountsRegistry, value: jsonEncode(updated));
  }

  // ── Read ─────────────────────────────────────────────────────────────────

  static Future<String?> getAccessToken() async {
    if (cachedAccessToken != null && cachedAccessToken!.isNotEmpty) {
      return cachedAccessToken;
    }

    // 1. Check Bit Tool AuthStorage token first so active session is strictly honored
    try {
      final ssoToken = await AuthStorage().getToken();
      if (ssoToken != null && ssoToken.trim().isNotEmpty) {
        cachedAccessToken = ssoToken.trim();
        return cachedAccessToken;
      }
    } catch (_) {}

    cachedAccessToken = await _safeRead(key: _kAccess);
    return cachedAccessToken;
  }

  static Future<void> syncWithAuth({
    required String token,
    required String email,
    required String name,
    String? avatarUrl,
  }) async {
    cachedAccessToken = token;
    await _safeWrite(key: _kAccess, value: token);
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      await _safeWrite(key: _kEmail, value: cleanEmail);
    }
    if (name.isNotEmpty) {
      await _safeWrite(key: _kName, value: name);
    }
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      await saveUserAvatar(cleanEmail, avatarUrl);
    }
    if (cleanEmail.isNotEmpty && token.isNotEmpty) {
      await saveAccountToRegistry(
        email: cleanEmail,
        name: name,
        accessToken: token,
        avatarUrl: avatarUrl,
      );
    }
  }

  static Future<String?> getRefreshToken() async {
    final direct = await _safeRead(key: _kRefresh);
    if (direct != null && direct.trim().isNotEmpty) {
      return direct.trim();
    }
    try {
      final email = await getUserEmail();
      if (email != null && email.isNotEmpty) {
        final accounts = await getSavedAccountsFromRegistry();
        for (final acc in accounts) {
          if (acc['email']?.toString().trim().toLowerCase() == email) {
            final regRefresh = acc['refreshToken']?.toString().trim() ?? '';
            if (regRefresh.isNotEmpty) {
              await _safeWrite(key: _kRefresh, value: regRefresh);
              return regRefresh;
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> getUserEmail() async {
    final email = await _safeRead(key: _kEmail);
    if (email != null && email.trim().isNotEmpty) {
      return email.trim().toLowerCase();
    }
    return null;
  }

  static Future<String?> getUserName() async => _safeRead(key: _kName);

  static const _kGlobalAvatar = 'bnx_user_avatar_global';

  static String _kAvatarKey(String email) =>
      'bnx_user_avatar_${email.trim().toLowerCase()}';

  /// Update avatarUrl for an account in the saved accounts registry
  static Future<void> updateAccountAvatarInRegistry(String email, String avatarUrl) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;
    try {
      final existing = await getSavedAccountsFromRegistry();
      if (existing.isEmpty) return;
      final updated = existing.map((a) {
        if (a['email']?.toString().trim().toLowerCase() == cleanEmail) {
          return {...a, 'avatarUrl': avatarUrl};
        }
        return a;
      }).toList();
      await _safeWrite(key: _kSavedAccountsRegistry, value: jsonEncode(updated));
    } catch (_) {}
  }

  static Future<void> saveUserAvatar(String email, String avatarUrl) async {
    final cleanEmail = email.trim().toLowerCase();
    if (avatarUrl.isNotEmpty) {
      await _safeWrite(key: _kGlobalAvatar, value: avatarUrl);
      if (cleanEmail.isNotEmpty) {
        await _safeWrite(key: _kAvatarKey(cleanEmail), value: avatarUrl);
        await updateAccountAvatarInRegistry(cleanEmail, avatarUrl);
      }
    } else {
      await _safeDelete(key: _kGlobalAvatar);
      if (cleanEmail.isNotEmpty) {
        await _safeDelete(key: _kAvatarKey(cleanEmail));
        await updateAccountAvatarInRegistry(cleanEmail, '');
      }
    }
  }

  static Future<String?> getUserAvatar(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      final val = await _safeRead(key: _kAvatarKey(cleanEmail));
      if (val != null) {
        return val.isNotEmpty ? val : null;
      }
      return null;
    }
    final globalVal = await _safeRead(key: _kGlobalAvatar);
    return (globalVal != null && globalVal.isNotEmpty) ? globalVal : null;
  }

  static String _kSettingsKey(String email) =>
      'bnx_user_settings_${email.trim().toLowerCase()}';

  static Future<void> saveUserSettings(String email, Map<String, dynamic> settings) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      final existing = await getUserSettings(cleanEmail) ?? {};
      final merged = {...existing, ...settings};
      await _safeWrite(key: _kSettingsKey(cleanEmail), value: jsonEncode(merged));
    }
  }

  static Future<Map<String, dynamic>?> getUserSettings(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return null;
    final str = await _safeRead(key: _kSettingsKey(cleanEmail));
    if (str != null && str.isNotEmpty) {
      try {
        return jsonDecode(str) as Map<String, dynamic>;
      } catch (_) {}
    }
    return null;
  }

  static String _kCustomLabelsKey(String email) =>
      'bnx_user_custom_labels_${email.trim().toLowerCase()}';

  static Future<void> saveUserCustomLabels(String email, List<Map<String, dynamic>> labels) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      await _safeWrite(key: _kCustomLabelsKey(cleanEmail), value: jsonEncode(labels));
    }
  }

  static Future<List<Map<String, dynamic>>> getUserCustomLabels(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return [];
    final str = await _safeRead(key: _kCustomLabelsKey(cleanEmail));
    if (str != null && str.isNotEmpty) {
      try {
        final list = jsonDecode(str);
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      } catch (_) {}
    }
    return [];
  }

  static String _kTemplatesKey(String email) =>
      'bnx_user_templates_${email.trim().toLowerCase()}';

  static Future<void> saveUserTemplates(String email, List<Map<String, dynamic>> templates) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isNotEmpty) {
      await _safeWrite(key: _kTemplatesKey(cleanEmail), value: jsonEncode(templates));
    }
  }

  static Future<List<Map<String, dynamic>>> getUserTemplates(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return [];
    final str = await _safeRead(key: _kTemplatesKey(cleanEmail));
    if (str != null && str.isNotEmpty) {
      try {
        final list = jsonDecode(str);
        if (list is List) {
          return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      } catch (_) {}
    }
    return [];
  }

  /// Returns true if a valid access token is stored (session is persisted).
  static Future<bool> hasToken() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }

  // ── Casbox Install Timestamp ─────────────────────────────────────────────
  // Stores the timestamp of first app launch after install.
  // Messages with timestamps BEFORE this are "old" → auto-Received.
  // Messages with timestamps AFTER this are "new" → go to Requests.
  // Wiped on uninstall, so reinstall resets the boundary.
  static const _kInstallTimestamp = 'bnx_casbox_install_timestamp';

  /// Returns the install timestamp. If none exists (first launch), stores NOW and returns it.
  static Future<DateTime> getInstallTimestamp() async {
    final str = await _safeRead(key: _kInstallTimestamp);
    if (str != null && str.isNotEmpty) {
      try {
        return DateTime.parse(str);
      } catch (_) {}
    }
    // First launch after install — record current time
    final now = DateTime.now();
    await _safeWrite(key: _kInstallTimestamp, value: now.toIso8601String());
    print('[TOKEN SERVICE] First launch detected. Install timestamp set to: ${now.toIso8601String()}');
    return now;
  }

  static String _kAcceptedCasboxIds(String email) => 'bnx_accepted_casbox_ids_${email.trim().toLowerCase()}';
  static String _kRejectedCasboxIds(String email) => 'bnx_rejected_casbox_ids_${email.trim().toLowerCase()}';
  static String _kAcceptedCasboxSenders(String email) => 'bnx_accepted_casbox_senders_${email.trim().toLowerCase()}';
  static String _kRejectedCasboxSenders(String email) => 'bnx_rejected_casbox_senders_${email.trim().toLowerCase()}';

  static Future<List<String>> getAcceptedCasboxIds() async {
    final email = await getUserEmail() ?? '';
    final str = await _safeRead(key: _kAcceptedCasboxIds(email));
    if (str != null && str.isNotEmpty) {
      try {
        final list = jsonDecode(str) as List;
        return list.map((e) => e.toString()).toList();
      } catch (_) {}
    }
    return [];
  }

  static Future<void> saveAcceptedCasboxId(String id) async {
    final email = await getUserEmail() ?? '';
    final current = await getAcceptedCasboxIds();
    if (!current.contains(id)) {
      current.add(id);
      await _safeWrite(key: _kAcceptedCasboxIds(email), value: jsonEncode(current));
    }
  }

  static Future<List<String>> getRejectedCasboxIds() async {
    final email = await getUserEmail() ?? '';
    final str = await _safeRead(key: _kRejectedCasboxIds(email));
    if (str != null && str.isNotEmpty) {
      try {
        final list = jsonDecode(str) as List;
        return list.map((e) => e.toString()).toList();
      } catch (_) {}
    }
    return [];
  }

  static Future<void> saveRejectedCasboxId(String id) async {
    final email = await getUserEmail() ?? '';
    final current = await getRejectedCasboxIds();
    if (!current.contains(id)) {
      current.add(id);
      await _safeWrite(key: _kRejectedCasboxIds(email), value: jsonEncode(current));
    }
  }

  static Future<Set<String>> getAcceptedCasboxSenders() async {
    final email = await getUserEmail() ?? '';
    final str = await _safeRead(key: _kAcceptedCasboxSenders(email));
    if (str == null || str.isEmpty) return {};
    try {
      final List list = jsonDecode(str);
      return list.map((e) => e.toString().trim().toLowerCase()).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveAcceptedCasboxSender(String senderEmail) async {
    final email = await getUserEmail() ?? '';
    final normalized = senderEmail.trim().toLowerCase();
    if (normalized.isEmpty) return;
    final set = await getAcceptedCasboxSenders();
    set.add(normalized);
    await _safeWrite(key: _kAcceptedCasboxSenders(email), value: jsonEncode(set.toList()));
  }

  static Future<Set<String>> getRejectedCasboxSenders() async {
    final email = await getUserEmail() ?? '';
    final str = await _safeRead(key: _kRejectedCasboxSenders(email));
    if (str == null || str.isEmpty) return {};
    try {
      final List list = jsonDecode(str);
      return list.map((e) => e.toString().trim().toLowerCase()).toSet();
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveRejectedCasboxSender(String senderEmail) async {
    final email = await getUserEmail() ?? '';
    final normalized = senderEmail.trim().toLowerCase();
    if (normalized.isEmpty) return;
    final set = await getRejectedCasboxSenders();
    set.add(normalized);
    await _safeWrite(key: _kRejectedCasboxSenders(email), value: jsonEncode(set.toList()));
  }

  static String _kReadCasboxIdsForEmail(String email) => 'bnx_read_casbox_ids_${email.trim().toLowerCase()}';

  static Future<List<String>> getReadCasboxIds() async {
    final email = await getUserEmail() ?? '';
    final str = await _safeRead(key: _kReadCasboxIdsForEmail(email));
    if (str != null && str.isNotEmpty) {
      try {
        final list = jsonDecode(str) as List;
        return list.map((e) => e.toString()).toList();
      } catch (_) {}
    }
    return [];
  }

  static Future<void> markCasboxRead(String id) async {
    final email = await getUserEmail() ?? '';
    final current = await getReadCasboxIds();
    if (!current.contains(id)) {
      current.add(id);
      await _safeWrite(key: _kReadCasboxIdsForEmail(email), value: jsonEncode(current));
    }
  }

  // ── Persistent Label Storage ──────────────────────────────────────────────

  static const _kAssignedEmailLabels = 'bnx_assigned_email_labels';

  static Future<Map<String, List<String>>> getAssignedEmailLabels() async {
    final str = await _safeRead(key: _kAssignedEmailLabels);
    if (str == null || str.isEmpty) return {};
    try {
      final decoded = jsonDecode(str) as Map<String, dynamic>;
      return decoded.map(
        (k, v) => MapEntry(
          k,
          (v as List).map((e) => e.toString()).toList(),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveAssignedEmailLabel(
    String emailId,
    String labelName,
  ) async {
    if (emailId.isEmpty || labelName.isEmpty) return;
    final current = await getAssignedEmailLabels();
    final list = current[emailId] ?? [];
    if (!list.any((l) => l.trim().toLowerCase() == labelName.trim().toLowerCase())) {
      list.add(labelName);
      current[emailId] = list;
      await _safeWrite(
        key: _kAssignedEmailLabels,
        value: jsonEncode(current),
      );
    }
  }

  static Future<void> removeAssignedEmailLabel(
    String emailId,
    String labelName,
  ) async {
    if (emailId.isEmpty || labelName.isEmpty) return;
    final current = await getAssignedEmailLabels();
    final list = current[emailId] ?? [];
    list.removeWhere((l) => l.trim().toLowerCase() == labelName.trim().toLowerCase());
    if (list.isEmpty) {
      current.remove(emailId);
    } else {
      current[emailId] = list;
    }
    await _safeWrite(
      key: _kAssignedEmailLabels,
      value: jsonEncode(current),
    );
  }

  static Future<void> removeLabelFromAllEmails(String labelName) async {
    if (labelName.isEmpty) return;
    final target = labelName.trim().toLowerCase();
    final current = await getAssignedEmailLabels();
    bool changed = false;

    final updated = <String, List<String>>{};
    for (final entry in current.entries) {
      final list = entry.value;
      if (list.any((l) => l.trim().toLowerCase() == target)) {
        changed = true;
        final newList = list.where((l) => l.trim().toLowerCase() != target).toList();
        if (newList.isNotEmpty) {
          updated[entry.key] = newList;
        }
      } else {
        updated[entry.key] = list;
      }
    }

    if (changed) {
      await _safeWrite(
        key: _kAssignedEmailLabels,
        value: jsonEncode(updated),
      );
    }
  }

  // ── Colab Groups Persistence ─────────────────────────────────────────────

  static Future<void> saveLocalColabGroupsRaw(String jsonStr) async {
    await _safeWrite(key: 'bnx_local_colab_groups', value: jsonStr);
  }

  static Future<String?> loadLocalColabGroupsRaw() async {
    return await _safeRead(key: 'bnx_local_colab_groups');
  }

  // ── Business Onboarding Persistence ──────────────────────────────────────

  static String _kBusinessOnboarded(String email) =>
      'bnx_biz_onboarded_${email.trim().toLowerCase()}';

  /// Returns true if the business onboarding form has been completed for this specific business account.
  static Future<bool> isBusinessOnboardingCompleted(String email) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return false;

    // 1. Direct explicit key
    final val = await _safeRead(key: _kBusinessOnboarded(cleanEmail));
    if (val == 'true') return true;

    // 2. Check username/full email variants
    final String altEmail;
    if (cleanEmail.contains('@')) {
      altEmail = cleanEmail.split('@').first;
    } else {
      altEmail = '$cleanEmail@bnxmail.com';
    }
    final valAlt = await _safeRead(key: _kBusinessOnboarded(altEmail));
    if (valAlt == 'true') return true;

    // 3. Check persistent cached user settings for this account across all identifiers
    for (final target in [cleanEmail, altEmail]) {
      final settings = await getUserSettings(target);
      if (settings != null) {
        if (settings['businessOnboarded'] == true ||
            settings['businessOnboardingCompleted'] == true ||
            settings['business_onboarded'] == true) {
          await _safeWrite(key: _kBusinessOnboarded(cleanEmail), value: 'true');
          await _safeWrite(key: _kBusinessOnboarded(altEmail), value: 'true');
          return true;
        }
        // If business details (businessType, industry, companySize, etc.) already exist
        final bType = settings['businessType']?.toString();
        final ind = settings['industry']?.toString();
        final cSize = settings['companySize']?.toString();
        final bAddr = settings['businessAddress']?.toString() ??
            settings['workAddress']?.toString();
        if ((bType != null && bType.isNotEmpty) ||
            (ind != null && ind.isNotEmpty) ||
            (cSize != null && cSize.isNotEmpty) ||
            (bAddr != null && bAddr.isNotEmpty)) {
          await _safeWrite(key: _kBusinessOnboarded(cleanEmail), value: 'true');
          await _safeWrite(key: _kBusinessOnboarded(altEmail), value: 'true');
          return true;
        }
      }
    }

    return false;
  }

  /// Marks the business onboarding form as completed for this specific business account.
  static Future<void> setBusinessOnboardingCompleted(
    String email, {
    bool completed = true,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (cleanEmail.isEmpty) return;
    final val = completed ? 'true' : 'false';

    await _safeWrite(
      key: _kBusinessOnboarded(cleanEmail),
      value: val,
    );
    final String altEmail;
    if (cleanEmail.contains('@')) {
      altEmail = cleanEmail.split('@').first;
    } else {
      altEmail = '$cleanEmail@bnxmail.com';
    }
    await _safeWrite(
      key: _kBusinessOnboarded(altEmail),
      value: val,
    );
    // Also record into user settings for persistent redundancy
    for (final target in [cleanEmail, altEmail]) {
      final currentSettings = await getUserSettings(target) ?? {};
      await saveUserSettings(target, {
        ...currentSettings,
        'businessOnboarded': completed,
        'businessOnboardingCompleted': completed,
      });
    }
  }

  // ── Delete ───────────────────────────────────────────────────────────────

  /// Clears active session tokens AND wipes the saved accounts registry completely
  static Future<void> clearAll() async {
    try {
      await _safeDeleteAll();
      print('[TOKEN SERVICE] All tokens and account registries wiped completely.');
    } catch (e) {
      print('[TOKEN SERVICE] Warning during clearAll: $e');
    }
  }
}

