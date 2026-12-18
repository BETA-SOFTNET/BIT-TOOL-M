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
    setUp(() {
      SharedPreferences.setMockInitialValues({});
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
  });
}
