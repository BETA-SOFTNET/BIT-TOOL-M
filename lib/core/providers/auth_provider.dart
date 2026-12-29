import 'package:flutter/foundation.dart';

import '../../features/manage_account/core/network/token_service.dart';
import '../api/api_exceptions.dart';
import '../auth/auth_storage.dart';
import '../auth/token_refresh_coordinator.dart';
import '../auth/url_token_helper.dart';
import '../models/user_model.dart';
import '../services/user_api_service.dart';

/// All possible states of authentication.
enum AuthStatus {
  unauthenticated,
  authenticating,
  authenticated,
  tokenExpired,
  authenticationError,
}

/// Centralized state management for authentication and the current user profile.
class AuthProvider extends ChangeNotifier {
  final AuthStorage _authStorage;
  final UserApiService _userApiService;
  final TokenRefreshCoordinator _refreshCoordinator;

  AuthStatus _status = AuthStatus.unauthenticated;
  UserModel? _user;
  String? _errorMessage;
  bool _isInitializing = false;
  bool _isInitialized = false;
  bool _lastFailureWasUnauthorized = false;
  Future<void>? _pendingFetch;

  AuthProvider({
    AuthStorage? authStorage,
    UserApiService? userApiService,
    TokenRefreshCoordinator? refreshCoordinator,
  }) : _authStorage = authStorage ?? AuthStorage(),
       _userApiService =
           userApiService ??
           UserApiService(authStorage: authStorage ?? AuthStorage()),
       _refreshCoordinator =
           refreshCoordinator ?? TokenRefreshCoordinator.instance;

  AuthStorage get authStorage => _authStorage;
  AuthStatus get status => _status;
  UserModel? get user => _user;
  String? get errorMessage => _errorMessage;

  bool get isInitialized => _isInitialized;
  bool get isAuthenticated =>
      _status == AuthStatus.authenticated && _user != null;
  bool get isLoading => _status == AuthStatus.authenticating;
  bool get hasError =>
      _status == AuthStatus.authenticationError ||
      _status == AuthStatus.tokenExpired;

  /// Main initialization flow executed when Bit Tool starts:
  /// 1. Inspect URL for ?token=... (SSO redirect flow)
  /// 2. If SSO token found, save to AuthStorage and fetch profile.
  /// 3. By default, do NOT auto-login any account on app startup. Clear any stale stored token
  ///    and remain in the unauthenticated state until the user explicitly signs in.
  /// 4. If [autoLogin] is true (e.g. for specific test scenarios), inspect AuthStorage for a persisted token.
  Future<void> initializeAuth({bool autoLogin = false}) async {
    if (_isInitializing) return;
    _isInitializing = true;

    try {
      // 1. Check for SSO token in URL redirect
      final urlToken = UrlTokenHelper.extractAndClearToken();
      if (urlToken != null && urlToken.trim().isNotEmpty) {
        _lastFailureWasUnauthorized = false;
        await _authStorage.saveToken(urlToken.trim());
        await fetchCurrentUser();
        return;
      }

      if (autoLogin) {
        var storedToken = await _authStorage.getToken();
        if (storedToken == null || storedToken.trim().isEmpty) {
          try {
            final serviceToken = await TokenService.getAccessToken();
            if (serviceToken != null && serviceToken.trim().isNotEmpty) {
              storedToken = serviceToken.trim();
              await _authStorage.saveToken(storedToken);
            }
          } catch (_) {}
        }
        if (storedToken != null && storedToken.trim().isNotEmpty) {
          await fetchCurrentUser();
          return;
        }
      }

      // Do NOT auto-login any account on app startup.
      // Clear any stored token so no account is auto-authenticated on launch.
      await _authStorage.removeToken();
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.unauthenticated;
      _user = null;
      _errorMessage = null;
      notifyListeners();
    } finally {
      _isInitializing = false;
      _isInitialized = true;
      notifyListeners();
    }
  }

  /// Fetches the authenticated user profile from GET /api/users/me.
  /// Deduplicates concurrent calls.
  Future<void> fetchCurrentUser({
    bool isRetry = false,
    bool forceRefresh = false,
  }) {
    if (_pendingFetch != null) {
      return _pendingFetch!;
    }

    _pendingFetch = _executeFetchCurrentUser(forceRefresh: forceRefresh);
    return _pendingFetch!;
  }

  Future<void> _executeFetchCurrentUser({bool forceRefresh = false}) async {
    _status = AuthStatus.authenticating;
    _errorMessage = null;
    notifyListeners();

    try {
      if (forceRefresh) {
        final refreshResult = await _refreshCoordinator.refresh(
          accountKey: _user?.email,
        );
        if (refreshResult.isRefreshed &&
            refreshResult.accessToken != null &&
            refreshResult.accessToken!.isNotEmpty) {
          await _authStorage.saveToken(refreshResult.accessToken!);
        } else if (refreshResult.isRevoked) {
          // Only clear stored session when refresh endpoint explicitly rejects the refresh token.
          await signOut();
          return;
        } else {
          // Transient error (timeout / offline / 5xx / missing refresh): keep tokens intact.
          _lastFailureWasUnauthorized = true;
          _status = AuthStatus.authenticationError;
          _errorMessage = refreshResult.errorMessage ??
              'Unable to restore session right now. Please try again.';
          return;
        }
      }

      final fetchedUser = await _userApiService.getCurrentUser();
      _user = fetchedUser;
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticated;
      _errorMessage = null;
    } on UnauthorizedException catch (e) {
      if (_user != null) {
        // Keep active authenticated user intact on transient/feature 401.
        _status = AuthStatus.authenticated;
        _errorMessage = null;
        return;
      }

      _lastFailureWasUnauthorized = true;

      // Expired access token on cold start/restore: attempt silent single-flight refresh once
      // before surfacing "Unable to restore session".
      if (!forceRefresh) {
        final refreshResult = await _refreshCoordinator.refresh();
        if (refreshResult.isRefreshed &&
            refreshResult.accessToken != null &&
            refreshResult.accessToken!.isNotEmpty) {
          await _authStorage.saveToken(refreshResult.accessToken!);
          try {
            final fetchedUser = await _userApiService.getCurrentUser();
            _user = fetchedUser;
            _lastFailureWasUnauthorized = false;
            _status = AuthStatus.authenticated;
            _errorMessage = null;
            return;
          } catch (retryError) {
            _lastFailureWasUnauthorized = retryError is UnauthorizedException;
            _status = AuthStatus.authenticationError;
            _errorMessage = retryError is ApiException
                ? retryError.message
                : 'Unable to connect to Bit tool services right now.';
            return;
          }
        }
        if (refreshResult.isRevoked) {
          // Refresh token explicitly rejected/revoked -> clear session and show Login.
          await signOut();
          return;
        }
        // Transient error (offline / timeout / 5xx): keep stored tokens intact for Retry.
        _status = AuthStatus.authenticationError;
        _errorMessage = refreshResult.errorMessage ?? e.message;
        return;
      }

      // Do NOT wipe stored tokens here; preserve session for retry.
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } on ForbiddenException catch (e) {
      // 403: Preserve token, display permission error
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } on ServerException catch (e) {
      // 500-504: Friendly server error with retry
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } on NetworkException catch (e) {
      // Connection failure with retry
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } on RequestTimeoutException catch (e) {
      // Timeout with retry
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } on ApiException catch (e) {
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
    } catch (_) {
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticationError;
      _errorMessage = 'Unable to connect to Bit tool services right now.';
    } finally {
      _pendingFetch = null;
      notifyListeners();
    }
  }

  /// Retries session restoration. When the prior failure was an unauthorized
  /// / expired-token error (or the stored JWT is expired/expiring), explicitly
  /// forces a single-flight token refresh before re-fetching the user profile
  /// instead of re-sending the expired access token.
  Future<void> retry() async {
    bool shouldForceRefresh = _lastFailureWasUnauthorized;
    if (!shouldForceRefresh) {
      final token = await _authStorage.getToken();
      if (token != null &&
          token.trim().isNotEmpty &&
          TokenRefreshCoordinator.isTokenExpiringSoon(token.trim())) {
        shouldForceRefresh = true;
      }
    }
    await fetchCurrentUser(isRetry: true, forceRefresh: shouldForceRefresh);
  }

  /// Authenticates using email and password.
  /// Sets error message to 'Invalid Credentials' on credential failure.
  Future<bool> signIn({required String email, required String password}) async {
    _status = AuthStatus.authenticating;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = await _userApiService.login(
        email: email,
        password: password,
      );
      _user = user;
      _lastFailureWasUnauthorized = false;
      _status = AuthStatus.authenticated;
      _errorMessage = null;
      notifyListeners();
      return true;
    } on InvalidCredentialsException catch (e) {
      _user = null;
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on UnauthorizedException {
      _user = null;
      _status = AuthStatus.authenticationError;
      _errorMessage = 'Invalid Credentials';
      notifyListeners();
      return false;
    } on NetworkException catch (e) {
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on RequestTimeoutException catch (e) {
      _status = AuthStatus.authenticationError;
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } on ApiException catch (e) {
      _status = AuthStatus.authenticationError;
      _errorMessage =
          e.message.toLowerCase().contains('credential') ||
              e.message.toLowerCase().contains('invalid')
          ? 'Invalid Credentials'
          : e.message;
      notifyListeners();
      return false;
    } catch (_) {
      _status = AuthStatus.authenticationError;
      _errorMessage = 'Invalid Credentials';
      notifyListeners();
      return false;
    }
  }

  /// Directly sets an authenticated user (e.g. after login response) and marks initialized.
  void setAuthenticatedUser(UserModel user) {
    _user = user;
    _lastFailureWasUnauthorized = false;
    _status = AuthStatus.authenticated;
    _errorMessage = null;
    _isInitialized = true;
    notifyListeners();
  }

  /// Quietly refreshes the current user profile in the background without
  /// altering [AuthStatus] if the request fails, preventing AuthGate flicker
  /// during account addition or switching.
  Future<void> refreshUserSilently() async {
    try {
      final fetchedUser = await _userApiService.getCurrentUser();
      _user = fetchedUser;
      _status = AuthStatus.authenticated;
      _errorMessage = null;
      notifyListeners();
    } catch (_) {
      // Keep current authenticated user if silent refresh fails
    }
  }

  /// Clears any transient error message.
  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  /// Clears local session and resets auth state.
  Future<void> signOut() async {
    await _authStorage.removeToken();
    try {
      await TokenService.clearAll();
    } catch (_) {}
    _user = null;
    _lastFailureWasUnauthorized = false;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    notifyListeners();
  }
}
