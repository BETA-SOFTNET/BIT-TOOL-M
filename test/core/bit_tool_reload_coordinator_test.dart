import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:bit_tools_backend/core/providers/auth_provider.dart';
import 'package:bit_tools_backend/core/providers/bit_tool_reload_coordinator.dart';
import 'package:bit_tools_backend/core/providers/theme_provider.dart';
import 'package:bit_tools_backend/core/models/user_model.dart';
import 'package:bit_tools_backend/core/widgets/responsive_shell.dart';

class _FakeReloadAuthProvider extends ChangeNotifier implements AuthProvider {
  int refreshCalls = 0;
  final UserModel _user = const UserModel(
    id: 42,
    email: 'ravinew2004@bnxmail.com',
    fullName: 'Rama Krishna',
  );

  @override
  UserModel? get user => _user;

  @override
  bool get isAuthenticated => true;

  @override
  AuthStatus get status => AuthStatus.authenticated;

  @override
  Future<void> refreshUserSilently() async {
    refreshCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('BitToolReloadCoordinator Unit Tests', () {
    test('coalesces concurrent reloadAll calls for the same accountKey', () async {
      final coordinator = BitToolReloadCoordinator();
      var notificationsCalls = 0;
      var contactsCalls = 0;
      final completer = Completer<void>();

      final tasks = <String, ReloadTask>{
        'notifications': () async {
          notificationsCalls++;
          await completer.future;
        },
        'contacts': () async {
          contactsCalls++;
        },
      };

      final future1 = coordinator.reloadAll(
        accountKey: 'ravinew2004@bnxmail.com',
        moduleTasks: tasks,
      );
      final future2 = coordinator.reloadAll(
        accountKey: 'RAVInew2004@bnxmail.com',
        moduleTasks: tasks,
      );

      expect(identical(future1, future2), isTrue);
      expect(coordinator.isReloading, isTrue);

      completer.complete();
      final results = await Future.wait([future1, future2]);

      expect(notificationsCalls, 1);
      expect(contactsCalls, 1);
      expect(results[0].cancelled, isFalse);
      expect(coordinator.isReloading, isFalse);
      expect(coordinator.isBlinking, isFalse);

      coordinator.dispose();
    });

    test('isolates partial module failures so remaining modules still succeed', () async {
      final coordinator = BitToolReloadCoordinator();
      var contactsUpdated = false;
      var notesUpdated = false;

      final result = await coordinator.reloadAll(
        accountKey: 'user@bnxmail.com',
        moduleTasks: {
          'calendar': () async => throw Exception('503 Service Unavailable'),
          'contacts': () async {
            contactsUpdated = true;
          },
          'notes': () async {
            notesUpdated = true;
          },
        },
      );

      expect(contactsUpdated, isTrue);
      expect(notesUpdated, isTrue);
      expect(result.hasFailures, isTrue);
      expect(
        result.moduleResults.firstWhere((r) => r.module == 'calendar').succeeded,
        isFalse,
      );
      expect(
        result.moduleResults.firstWhere((r) => r.module == 'contacts').succeeded,
        isTrue,
      );
      expect(
        result.moduleResults.firstWhere((r) => r.module == 'notes').succeeded,
        isTrue,
      );

      coordinator.dispose();
    });

    test('marks prior reload cancelled when active account switches mid-reload', () async {
      final coordinator = BitToolReloadCoordinator();
      final slowOldCompleter = Completer<void>();

      final oldFuture = coordinator.reloadAll(
        accountKey: 'accountA@bnxmail.com',
        moduleTasks: {
          'notifications': () => slowOldCompleter.future,
        },
      );

      final newFuture = coordinator.reloadAll(
        accountKey: 'accountB@bnxmail.com',
        moduleTasks: {
          'notifications': () async {},
        },
      );

      final newResult = await newFuture;
      expect(newResult.cancelled, isFalse);
      expect(newResult.accountKey, 'accountb@bnxmail.com');

      slowOldCompleter.complete();
      final oldResult = await oldFuture;
      expect(oldResult.cancelled, isTrue);

      coordinator.dispose();
    });
  });

  group('ResponsiveShell Swipe-Down Full-App Blink Reload Widget Tests', () {
    testWidgets(
      'swipe down on Home and Profile triggers coordinated refresh without blanking cards',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final fakeAuth = _FakeReloadAuthProvider();
        final themeProvider = ThemeProvider();

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>.value(value: fakeAuth),
              ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
            ],
            child: const MaterialApp(
              home: ResponsiveShell(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome back, Rama Krishna'), findsOneWidget);
        expect(find.text('Calculator'), findsOneWidget);

        // Swipe down on Home dashboard
        await tester.drag(
          find.text('Welcome back, Rama Krishna'),
          const Offset(0, 320),
        );
        await tester.pumpAndSettle();

        expect(fakeAuth.refreshCalls, 1);
        expect(find.text('Calculator'), findsOneWidget);

        // Switch to Profile tab and swipe down
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(find.text('Manage your Account'), findsOneWidget);

        await tester.drag(
          find.text('Rama Krishna'),
          const Offset(0, 320),
        );
        await tester.pumpAndSettle();

        expect(fakeAuth.refreshCalls, 2);
        expect(find.text('Manage your Account'), findsOneWidget);
      },
    );
  });
}
