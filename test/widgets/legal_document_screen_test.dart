import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bit_tools_backend/features/legal/legal_document_screen.dart';

void main() {
  group('LegalDocumentScreen Widget Tests', () {
    testWidgets('renders Privacy Policy UI with sections and office cards', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LegalDocumentScreen.privacyPolicy(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Legal & Privacy'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(
        find.text('Last updated: December 17, 2026 • BETA Softnet Pvt Ltd'),
        findsOneWidget,
      );
      expect(find.text('1. Introduction'), findsOneWidget);
      expect(find.text('7. Contact Us'), findsOneWidget);
      expect(find.text('BETA Softnet Pvt Ltd — Tiruvallur'), findsOneWidget);
      expect(find.text('BETA Softnet Pvt Ltd — Vellore'), findsOneWidget);
      expect(find.text('support@betasoftnet.com'), findsOneWidget);
      expect(find.text('Back to Home'), findsNothing);
    });

    testWidgets('renders Terms & Conditions UI on mobile viewport', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LegalDocumentScreen.termsAndConditions(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Legal & Terms'), findsOneWidget);
      expect(find.text('Terms & Conditions'), findsOneWidget);
      expect(find.text('1. Acceptance of Terms'), findsOneWidget);
      expect(find.text('7. Contact Information'), findsOneWidget);
      expect(find.text('support@betasoftnet.com'), findsOneWidget);
      expect(find.text('Back to Home'), findsNothing);
    });
  });
}
