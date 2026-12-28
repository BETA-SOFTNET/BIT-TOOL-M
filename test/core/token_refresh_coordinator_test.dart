import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bit_tools_backend/core/api/api_client.dart';
import 'package:bit_tools_backend/core/api/api_exceptions.dart';
import 'package:bit_tools_backend/core/auth/auth_storage.dart';
import 'package:bit_tools_backend/core/auth/token_refresh_coordinator.dart';
import 'package:bit_tools_backend/core/providers/auth_provider.dart';
import 'package:bit_tools_backend/core/providers/notification_provider.dart';
import 'package:bit_tools_backend/core/services/notification_api_service.dart';
import 'package:bit_tools_backend/core/services/user_api_service.dart';

class _InMemoryAuthStorage implements AuthStorage {
  String? _token;

  @override
  Future<void> saveToken(String token) async => _token = token;

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<void> removeToken() async => _token = null;

  @override
  Future<bool> hasToken() async => _token != null && _token!.isNotEmpty;
}

void main() {
  const dummyUserJson = '''
  {
    "success": true,
    "data": {
      "id": 10,
      "email": "ravinew2004@bnxmail.com",
      "fullName": "Ravi Kumar"
    }
  }
  ''';

  group('401 Silent Refresh & Session Persistence Tests', () {
    test(
      '401 on GET /notifications -> silent refresh succeeds -> retries once and returns 200 without wiping tokens',
      () async {
        final storage = _InMemoryAuthStorage();
        await storage.saveToken('EXPIRED_ACCESS_TOKEN');
        var storedRefreshToken = 'VALID_REFRESH_TOKEN';
        var refreshCalls = 0;
        var notificationCalls = 0;
        var revokedCalled = false;

        late final ApiClient apiClient;
        final mockHttp = MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            refreshCalls++;
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'accessToken': 'FRESH_ACCESS_TOKEN',
                  'refreshToken': 'FRESH_REFRESH_TOKEN',
                },
              }),
              200,
            );
          }
          if (request.url.path == '/api/users/me') {
            return http.Response(dummyUserJson, 200);
          }
          if (request.url.path.endsWith('/notifications')) {
            notificationCalls++;
            if (request.headers['Authorization'] == 'Bearer EXPIRED_ACCESS_TOKEN') {
              return http.Response(
                '{"status":"error","message":"Invalid token or token has expired"}',
                401,
              );
            }
            if (request.headers['Authorization'] == 'Bearer FRESH_ACCESS_TOKEN') {
              return http.Response(
                '[{"id":"n-1","title":"Hello","message":"Synced","isRead":false}]',
                200,
              );
            }
          }
          return http.Response('Not Found', 404);
        });

        final coordinator = TokenRefreshCoordinator(
          httpClient: mockHttp,
          readRefreshToken: () async => storedRefreshToken,
          readAccountKey: () async => 'ravinew2004@bnxmail.com',
          saveTokens: ({required accessToken, String? refreshToken}) async {
            await storage.saveToken(accessToken);
            if (refreshToken != null) storedRefreshToken = refreshToken;
          },
          onSessionRevoked: () async => revokedCalled = true,
        );

        apiClient = ApiClient(
          client: mockHttp,
          refreshCoordinator: coordinator,
        );

        final authProvider = AuthProvider(
          authStorage: storage,
          userApiService: UserApiService(
            apiClient: apiClient,
            authStorage: storage,
          ),
        );
        await authProvider.initializeAuth(autoLogin: true);

        final notificationProvider = NotificationProvider(
          apiService: NotificationApiService(
            apiClient: apiClient,
            authStorage: storage,
          ),
          authProvider: authProvider,
        );

        await notificationProvider.fetchNotifications();

        expect(refreshCalls, 1);
        expect(notificationCalls, 2); // initial 401 + 1 retry -> 200
        expect(revokedCalled, isFalse);
        expect(authProvider.isAuthenticated, isTrue);
        expect(await storage.getToken(), 'FRESH_ACCESS_TOKEN');
        expect(storedRefreshToken, 'FRESH_REFRESH_TOKEN');
        expect(notificationProvider.status, NotificationStatus.loaded);
        expect(notificationProvider.notifications.length, 1);

        notificationProvider.dispose();
      },
    );

    test(
      'Concurrent 401 responses share a single refresh call (single-flight lock)',
      () async {
        final storage = _InMemoryAuthStorage();
        await storage.saveToken('EXPIRED_TOKEN');
        var refreshCalls = 0;

        final mockHttp = MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            refreshCalls++;
            await Future<void>.delayed(const Duration(milliseconds: 40));
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {'accessToken': 'NEW_SHARED_TOKEN'},
              }),
              200,
            );
          }
          if (request.headers['Authorization'] == 'Bearer EXPIRED_TOKEN') {
            return http.Response(
              '{"status":"error","message":"Invalid token or token has expired"}',
              401,
            );
          }
          if (request.headers['Authorization'] == 'Bearer NEW_SHARED_TOKEN') {
            return http.Response('{"ok": true}', 200);
          }
          return http.Response('Unauthorized', 401);
        });

        final coordinator = TokenRefreshCoordinator(
          httpClient: mockHttp,
          readRefreshToken: () async => 'REFRESH_1',
          readAccountKey: () async => 'ravinew2004@bnxmail.com',
          saveTokens: ({required accessToken, refreshToken}) async {
            await storage.saveToken(accessToken);
          },
        );

        final apiClient = ApiClient(
          client: mockHttp,
          refreshCoordinator: coordinator,
        );

        final results = await Future.wait([
          apiClient.get(
            Uri.parse('https://api.bit-tool.com/api/notifications'),
            token: 'EXPIRED_TOKEN',
          ),
          apiClient.get(
            Uri.parse('https://api.bit-tool.com/api/contacts/get'),
            token: 'EXPIRED_TOKEN',
          ),
          apiClient.get(
            Uri.parse('https://api.bit-tool.com/api/calculator/history'),
            token: 'EXPIRED_TOKEN',
          ),
        ]);

        expect(refreshCalls, 1);
        expect(results.length, 3);
        expect(await storage.getToken(), 'NEW_SHARED_TOKEN');
      },
    );

    test(
      'Refresh 500 / network timeout keeps tokens intact and does NOT sign user out',
      () async {
        final storage = _InMemoryAuthStorage();
        await storage.saveToken('ACCESS_TOKEN_STILL_SAVED');
        var refreshCalls = 0;
        var revokedCalled = false;

        final mockHttp = MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            refreshCalls++;
            return http.Response('{"message":"Upstream timeout"}', 503);
          }
          if (request.url.path == '/api/users/me') {
            return http.Response(dummyUserJson, 200);
          }
          return http.Response(
            '{"status":"error","message":"Invalid token or token has expired"}',
            401,
          );
        });

        final coordinator = TokenRefreshCoordinator(
          httpClient: mockHttp,
          readRefreshToken: () async => 'REFRESH_1',
          readAccountKey: () async => 'ravinew2004@bnxmail.com',
          saveTokens: ({required accessToken, refreshToken}) async {
            await storage.saveToken(accessToken);
          },
          onSessionRevoked: () async => revokedCalled = true,
        );

        final apiClient = ApiClient(
          client: mockHttp,
          refreshCoordinator: coordinator,
        );

        final authProvider = AuthProvider(
          authStorage: storage,
          userApiService: UserApiService(
            apiClient: apiClient,
            authStorage: storage,
          ),
        );
        await authProvider.initializeAuth(autoLogin: true);

        await expectLater(
          apiClient.get(
            Uri.parse('https://api.bit-tool.com/api/notifications'),
            token: 'ACCESS_TOKEN_STILL_SAVED',
          ),
          throwsA(isA<ServerException>()),
        );

        expect(refreshCalls, 1);
        expect(revokedCalled, isFalse);
        expect(authProvider.isAuthenticated, isTrue);
        expect(await storage.getToken(), 'ACCESS_TOKEN_STILL_SAVED');
      },
    );

    test(
      'Explicit 401/403 from refresh endpoint triggers revocation, and manual signOut clears tokens',
      () async {
        final storage = _InMemoryAuthStorage();
        await storage.saveToken('ACCESS_1');
        var revokedCalled = false;

        final mockHttp = MockClient((request) async {
          if (request.url.path == '/api/auth/refresh') {
            return http.Response('{"message":"Refresh token revoked"}', 401);
          }
          if (request.url.path == '/api/users/me') {
            return http.Response(dummyUserJson, 200);
          }
          return http.Response('{"message":"Token expired"}', 401);
        });

        final coordinator = TokenRefreshCoordinator(
          httpClient: mockHttp,
          readRefreshToken: () async => 'REVOKED_REFRESH',
          readAccountKey: () async => 'ravinew2004@bnxmail.com',
          saveTokens: ({required accessToken, refreshToken}) async {
            await storage.saveToken(accessToken);
          },
          onSessionRevoked: () async => revokedCalled = true,
        );

        final apiClient = ApiClient(
          client: mockHttp,
          refreshCoordinator: coordinator,
        );

        final authProvider = AuthProvider(
          authStorage: storage,
          userApiService: UserApiService(
            apiClient: apiClient,
            authStorage: storage,
          ),
        );
        await authProvider.initializeAuth(autoLogin: true);

        await expectLater(
          apiClient.get(
            Uri.parse('https://api.bit-tool.com/api/notifications'),
            token: 'ACCESS_1',
          ),
          throwsA(isA<UnauthorizedException>()),
        );
        expect(revokedCalled, isTrue);

        // Manual sign-out still wipes token and unauthenticates provider
        await authProvider.signOut();
        expect(authProvider.isAuthenticated, isFalse);
        expect(await storage.hasToken(), isFalse);
      },
    );
  });
}
