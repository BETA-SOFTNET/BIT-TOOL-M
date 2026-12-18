import 'dart:convert';
import 'package:bit_tools_backend/core/api/api_client.dart';
import 'package:bit_tools_backend/core/auth/auth_storage_io.dart';
import 'package:bit_tools_backend/core/providers/auth_provider.dart';
import 'package:bit_tools_backend/core/providers/calculator_provider.dart';
import 'package:bit_tools_backend/core/providers/notification_provider.dart';
import 'package:bit_tools_backend/core/providers/session_provider.dart';
import 'package:bit_tools_backend/core/providers/theme_provider.dart';
import 'package:bit_tools_backend/core/services/user_api_service.dart';
import 'package:bit_tools_backend/core/widgets/auth_gate.dart';
import 'package:bit_tools_backend/core/widgets/responsive_shell.dart';
import 'package:bit_tools_backend/features/auth/pages/login_screen.dart';
import 'package:bit_tools_backend/features/manage_account/core/network/token_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const validUserJson = '''
  {
    "success": true,
    "message": "Profile fetched",
    "data": {
      "id": 77,
      "email": "ravi@bnxmail.com",
      "firstName": "Ravi",
      "lastName": "Kumar",
      "accountType": "BUSINESS",
      "isPrimary": true
    }
  }
  ''';

  Widget buildApp(AuthProvider authProvider) {
    return ProviderScope(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
          ChangeNotifierProvider(
            create: (_) => NotificationProvider(authProvider: authProvider),
          ),
          ChangeNotifierProvider(create: (_) => SessionProvider()),
          ChangeNotifierProvider(
            create: (ctx) => CalculatorProvider(
              ctx.read<SessionProvider>(),
              null,
              authProvider,
            ),
          ),
        ],
        child: const MaterialApp(home: AuthGate()),
      ),
    );
  }

  group('AuthGate First-Launch & Auto-Login Workflow Tests', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await TokenService.clearAll();
    });

    testWidgets('Unauthenticated user sees LoginScreen first, never ResponsiveShell', (tester) async {
      final storage = AuthStorageIo();
      final authProvider = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(
          apiClient: ApiClient(
            client: MockClient((_) async => http.Response('{}', 401)),
          ),
          authStorage: storage,
        ),
      );
      await authProvider.initializeAuth(autoLogin: true);

      await tester.pumpWidget(buildApp(authProvider));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ResponsiveShell), findsNothing);
    });

    testWidgets('Persisted token auto-logs in to ResponsiveShell, and signOut returns to LoginScreen', (tester) async {
      final storage = AuthStorageIo();
      await storage.saveToken('SAVED_USER_TOKEN');

      final authProvider = AuthProvider(
        authStorage: storage,
        userApiService: UserApiService(
          apiClient: ApiClient(
            client: MockClient((_) async => http.Response(utf8.decode(validUserJson.codeUnits), 200)),
          ),
          authStorage: storage,
        ),
      );
      await authProvider.initializeAuth(autoLogin: true);

      await tester.pumpWidget(buildApp(authProvider));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ResponsiveShell), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);

      // Explicit sign out must return user to LoginScreen
      await authProvider.signOut();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(ResponsiveShell), findsNothing);
    });

    testWidgets('Mobile Profile shows separate Switch & Add Account options, dropdown shows saved accounts, and switching goes through SplashScreen to Home', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      try {
        await TokenService.saveAccountToRegistry(
          email: 'ravi@bnxmail.com',
          name: 'Ravi Kumar',
          accessToken: 'TOKEN_RAVI',
        );
        await TokenService.saveAccountToRegistry(
          email: 'ananya@bnxmail.com',
          name: 'Ananya Sharma',
          accessToken: 'TOKEN_ANANYA',
        );

        final storage = AuthStorageIo();
        await storage.saveToken('TOKEN_RAVI');

        const ananyaJson = '''
        {
          "success": true,
          "message": "Profile fetched",
          "data": {
            "id": 88,
            "email": "ananya@bnxmail.com",
            "firstName": "Ananya",
            "lastName": "Sharma",
            "accountType": "PERSONAL",
            "isPrimary": true
          }
        }
        ''';

        final authProvider = AuthProvider(
          authStorage: storage,
          userApiService: UserApiService(
            apiClient: ApiClient(
              client: MockClient((req) async {
                final token = await storage.getToken();
                if (token == 'TOKEN_ANANYA') {
                  return http.Response(utf8.decode(ananyaJson.codeUnits), 200);
                }
                return http.Response(utf8.decode(validUserJson.codeUnits), 200);
              }),
            ),
            authStorage: storage,
          ),
        );
        await authProvider.initializeAuth(autoLogin: true);

        await tester.pumpWidget(buildApp(authProvider));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.byType(ResponsiveShell), findsOneWidget);
        expect(find.text('Welcome back, Ravi Kumar'), findsOneWidget);

        // Open Profile tab
        await tester.tap(find.text('Profile'));
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Switch another account'), findsOneWidget);
        expect(find.text('Add another account'), findsOneWidget);
        expect(find.text('Switch or Add Account'), findsNothing);

        // Open Switch another account dropdown
        await tester.tap(find.text('Switch another account'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('ananya@bnxmail.com'));
        expect(find.text('ananya@bnxmail.com'), findsOneWidget);
        expect(find.text('Active'), findsOneWidget);

        // Tap the other account -> should switch directly to Home with no LoginScreen in between
        await tester.tap(find.text('ananya@bnxmail.com'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(ResponsiveShell), findsOneWidget);
        expect(authProvider.user?.email, isNot('ravi@bnxmail.com'));
        expect(find.text('Welcome back, ${authProvider.user?.displayName}'), findsOneWidget);

        // Sign out of all accounts returns to LoginScreen
        await authProvider.signOut();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(LoginScreen), findsOneWidget);
      } finally {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Mobile Profile: Sign out of this account loads other account, Sign out of all accounts returns to LoginScreen, and Back returns to Home', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      try {
        await TokenService.saveAccountToRegistry(
          email: 'ravi@bnxmail.com',
          name: 'Ravi Kumar',
          accessToken: 'TOKEN_RAVI',
        );
        await TokenService.saveAccountToRegistry(
          email: 'ananya@bnxmail.com',
          name: 'Ananya Sharma',
          accessToken: 'TOKEN_ANANYA',
        );

        final storage = AuthStorageIo();
        await storage.saveToken('TOKEN_RAVI');

        const ananyaJson = '''
        {
          "success": true,
          "message": "Profile fetched",
          "data": {
            "id": 88,
            "email": "ananya@bnxmail.com",
            "firstName": "Ananya",
            "lastName": "Sharma",
            "accountType": "PERSONAL",
            "isPrimary": true
          }
        }
        ''';

        final authProvider = AuthProvider(
          authStorage: storage,
          userApiService: UserApiService(
            apiClient: ApiClient(
              client: MockClient((_) async {
                final token = await storage.getToken();
                if (token == 'TOKEN_ANANYA') {
                  return http.Response(utf8.decode(ananyaJson.codeUnits), 200);
                }
                if (token == 'TOKEN_RAVI') {
                  return http.Response(utf8.decode(validUserJson.codeUnits), 200);
                }
                return http.Response('{}', 401);
              }),
            ),
            authStorage: storage,
          ),
        );
        await authProvider.initializeAuth(autoLogin: true);

        await tester.pumpWidget(buildApp(authProvider));
        await tester.pump(const Duration(milliseconds: 300));

        // Open Profile tab -> verify Back navigates to Home instead of closing
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Sign out of this account'), findsOneWidget);
        expect(find.text('Sign out of all accounts'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Welcome back, Ravi Kumar'), findsOneWidget);

        // Open Profile again and tap "Sign out of this account" -> loads Ananya Sharma on Home
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign out of this account'));
        await tester.tap(find.text('Sign out of this account'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(ResponsiveShell), findsOneWidget);
        expect(authProvider.user?.email, isNot('ravi@bnxmail.com'));
        expect(find.text('Welcome back, ${authProvider.user?.displayName}'), findsOneWidget);

        // Open Profile and tap "Sign out of all accounts" -> returns to LoginScreen
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign out of all accounts'));
        await tester.tap(find.text('Sign out of all accounts'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(ResponsiveShell), findsNothing);
      } finally {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
