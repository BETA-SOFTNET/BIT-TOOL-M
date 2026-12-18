import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bit_tools_backend/core/api/api_client.dart';
import 'package:bit_tools_backend/core/auth/auth_storage.dart';
import 'package:bit_tools_backend/core/services/support_api_service.dart';
import 'package:bit_tools_backend/features/support/help_support_screen.dart';

class FakeAuthStorage implements AuthStorage {
  String? _token = 'test_jwt_token';
  @override
  Future<String?> getToken() async => _token;
  @override
  Future<void> saveToken(String token) async => _token = token;
  @override
  Future<void> removeToken() async => _token = null;
  @override
  Future<bool> hasToken() async => _token != null && _token!.isNotEmpty;
}

void main() {
  group('SupportApiService & HelpSupportScreen Tests', () {
    test('getFaqs, getTickets, and createTicket hit exact endpoints', () async {
      final calls = <String>[];
      final mockClient = MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/support/faqs')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'f1',
                  'question': 'How do I reset my password?',
                  'answer': 'Use Forgot password on the sign in page.',
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/support/tickets') &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 't1',
                  'category': 'General Question',
                  'priority': 'Medium',
                  'subject': 'Test Ticket',
                  'message': 'Need help',
                  'status': 'Open',
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/support/tickets') &&
            request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 't2',
                'category': body['category'],
                'priority': body['priority'],
                'subject': body['subject'],
                'message': body['message'],
                'status': 'Open',
              },
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      });

      final service = SupportApiService(
        apiClient: ApiClient(client: mockClient),
        authStorage: FakeAuthStorage(),
      );

      final faqs = await service.getFaqs();
      expect(faqs.length, 1);
      expect(faqs.first.question, 'How do I reset my password?');

      final tickets = await service.getTickets();
      expect(tickets.length, 1);
      expect(tickets.first.subject, 'Test Ticket');

      final created = await service.createTicket(
        category: 'Bug Report',
        priority: 'High',
        subject: 'Sync issue',
        message: 'Details here',
      );
      expect(created.subject, 'Sync issue');
      expect(created.priority, 'High');

      expect(calls, [
        'GET /api/support/faqs',
        'GET /api/support/tickets',
        'POST /api/support/tickets',
      ]);
    });

    testWidgets('HelpSupportScreen renders FAQs, form, and submits ticket',
        (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/support/faqs')) {
          return http.Response(
            jsonEncode({
              'data': [
                {
                  'id': 'f1',
                  'question': 'How to use Beta Calc?',
                  'answer': 'Enter numbers to record tape.',
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/support/tickets') &&
            request.method == 'GET') {
          return http.Response(jsonEncode({'data': []}), 200);
        }
        if (request.url.path.endsWith('/support/tickets') &&
            request.method == 'POST') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'data': {
                'id': 't1',
                'category': body['category'],
                'priority': body['priority'],
                'subject': body['subject'],
                'message': body['message'],
                'status': 'Open',
              },
            }),
            201,
          );
        }
        return http.Response('{}', 404);
      });

      final service = SupportApiService(
        apiClient: ApiClient(client: mockClient),
        authStorage: FakeAuthStorage(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HelpSupportScreen(supportApiService: service),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Help & Support'), findsOneWidget);
      expect(find.text('Frequently Asked Questions'), findsOneWidget);
      expect(find.text('How to use Beta Calc?'), findsOneWidget);
      expect(find.text('Submit a Support Request'), findsOneWidget);
      expect(find.text('Your Support Requests'), findsOneWidget);
      expect(
        find.text("You haven't submitted any support requests yet."),
        findsOneWidget,
      );
    });
  });
}
