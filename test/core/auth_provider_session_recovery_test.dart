import 'dart:convert';
import 'package:bit_tools_backend/core/api/api_client.dart';
import 'package:bit_tools_backend/core/auth/auth_storage.dart';
import 'package:bit_tools_backend/core/auth/token_refresh_coordinator.dart';
import 'package:bit_tools_backend/core/providers/auth_provider.dart';
import 'package:bit_tools_backend/core/services/user_api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _InMemoryAuthStorage implements AuthStorage {
  String? token;

  @override
  Future<String?> getToken() async => token;

  @override
  Future<bool> hasToken() async => token != null && token!.trim().isNotEmpty;

  @override
  Future<void> removeToken() async => token = null;

  @override
  Future<void> saveToken(String token) async => this.token = token;
}

String _makeExpiredJwt() {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'}))).replaceAll('=', '');
  final expiredExp = DateTime.now().toUtc().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
  final payload = base64Url.encode(utf8.encode(jsonEncode({'sub': '42', 'exp': expiredExp}))).replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  group('AuthProvider Session Recovery & Retry Tests', () {
    test('expired access token + valid refresh token silently refreshes on startup without error screen', () async {
      final storage = _InMemoryAuthStorage()..token = 'expired-access';
      String? savedRefresh = 'valid-refresh';
      var refreshCalls = 0;

      final coordinator = TokenRefreshCoordinator(
        httpClient: MockClient((request) async {
          expect(request.url.path, '/api/auth/refresh');
          refreshCalls++;
          return http.Response(
            jsonEncode({
              'data': {
                'accessToken': 'fresh-access-1',
                'refreshToken': 'fresh-refresh-1',
              },
            }),
            200,
          );
        }),
        readRefreshToken: () async => savedRefresh,
        readAccountKey: () async => 'user@bnxmail.com',
        saveTokens: ({required accessToken, refreshToken}) async {
          storage.token = accessToken;
          savedRefresh = refreshToken;
        },
      );

      final apiClient = ApiClient(
        refreshCoordinator: coordinator,
        client: MockClient((request) async {
          if (request.headers['Authorization'] == 'Bearer expired-access') {
            return http.Response(
              jsonEncode({'message': 'Access token expired'}),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'id': 42, 'email': 'user@bnxmail.com', 'name': 'Ravi'},
            }),
            200,
          );
        }),
      );

      final auth = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(apiClient: apiClient, authStorage: storage),
        refreshCoordinator: coordinator,
      );

      await auth.fetchCurrentUser();

      expect(refreshCalls, 1);
      expect(auth.status, AuthStatus.authenticated);
      expect(auth.user?.email, 'user@bnxmail.com');
      expect(storage.token, 'fresh-access-1');
    });

    test('retry() forces token refresh first and restores user into Home without signing out', () async {
      final expiredJwt = _makeExpiredJwt();
      final storage = _InMemoryAuthStorage()..token = expiredJwt;
      var isOnline = false;
      var refreshCalls = 0;
      var meCallsWithExpiredToken = 0;

      final coordinator = TokenRefreshCoordinator(
        httpClient: MockClient((request) async {
          refreshCalls++;
          if (!isOnline) {
            return http.Response('Service Unavailable', 503);
          }
          return http.Response(
            jsonEncode({
              'data': {
                'accessToken': 'restored-access',
                'refreshToken': 'restored-refresh',
              },
            }),
            200,
          );
        }),
        readRefreshToken: () async => 'valid-refresh',
        readAccountKey: () async => 'user@bnxmail.com',
        saveTokens: ({required accessToken, refreshToken}) async {
          storage.token = accessToken;
        },
      );

      final apiClient = ApiClient(
        refreshCoordinator: coordinator,
        client: MockClient((request) async {
          if (request.headers['Authorization'] == 'Bearer $expiredJwt') {
            meCallsWithExpiredToken++;
            return http.Response(
              jsonEncode({'message': 'Access token expired'}),
              401,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {'id': 42, 'email': 'user@bnxmail.com', 'name': 'Ravi'},
            }),
            200,
          );
        }),
      );

      final auth = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(apiClient: apiClient, authStorage: storage),
        refreshCoordinator: coordinator,
      );

      // Initial attempt while offline/503 -> stays on error screen with token intact
      await auth.fetchCurrentUser();
      expect(auth.status, AuthStatus.authenticationError);
      expect(storage.token, expiredJwt);
      final expiredCallsBeforeRetry = meCallsWithExpiredToken;

      // Back online -> tapping Retry refreshes explicitly FIRST and restores session
      isOnline = true;
      await auth.retry();
      expect(refreshCalls, greaterThanOrEqualTo(2));
      expect(meCallsWithExpiredToken, expiredCallsBeforeRetry);
      expect(auth.status, AuthStatus.authenticated);
      expect(auth.user?.email, 'user@bnxmail.com');
      expect(storage.token, 'restored-access');
    });

    test('500 during retry keeps tokens intact and stays on retry state', () async {
      final expiredJwt = _makeExpiredJwt();
      final storage = _InMemoryAuthStorage()..token = expiredJwt;

      final coordinator = TokenRefreshCoordinator(
        httpClient: MockClient((request) async {
          return http.Response('Internal Server Error', 500);
        }),
        readRefreshToken: () async => 'valid-refresh',
        readAccountKey: () async => 'user@bnxmail.com',
        saveTokens: ({required accessToken, refreshToken}) async {
          storage.token = accessToken;
        },
      );

      final apiClient = ApiClient(
        refreshCoordinator: coordinator,
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({'message': 'Access token expired'}),
            401,
          );
        }),
      );

      final auth = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(
          apiClient: apiClient,
          authStorage: storage,
        ),
        refreshCoordinator: coordinator,
      );

      await auth.retry();

      expect(auth.status, AuthStatus.authenticationError);
      expect(storage.token, expiredJwt);
    });

    test('explicit 401 revocation from refresh endpoint clears session and signs out', () async {
      final expiredJwt = _makeExpiredJwt();
      final storage = _InMemoryAuthStorage()..token = expiredJwt;

      final coordinator = TokenRefreshCoordinator(
        httpClient: MockClient((request) async {
          return http.Response(
            jsonEncode({'message': 'Refresh token revoked'}),
            401,
          );
        }),
        readRefreshToken: () async => 'revoked-refresh',
        readAccountKey: () async => 'user@bnxmail.com',
        saveTokens: ({required accessToken, refreshToken}) async {
          storage.token = accessToken;
        },
      );

      final apiClient = ApiClient(
        refreshCoordinator: coordinator,
        client: MockClient((request) async {
          return http.Response(
            jsonEncode({'message': 'Access token expired'}),
            401,
          );
        }),
      );

      final auth = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(
          apiClient: apiClient,
          authStorage: storage,
        ),
        refreshCoordinator: coordinator,
      );

      await auth.fetchCurrentUser();

      expect(auth.status, AuthStatus.unauthenticated);
      expect(storage.token, isNull);
    });
  });
}
