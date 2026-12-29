import 'dart:convert';
import 'package:bit_tools_backend/bnx_2fa_export/bnx_2fa_export.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('BnxTwoFactorApiService End-to-End Flow Tests', () {
    test('login returns requires2fa=true when backend responds 2FA_REQUIRED', () async {
      final service = BnxTwoFactorApiService(
        baseUrl: 'https://api.bnxmail.com',
        clientFactory: () => MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/auth/login');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['email'], 'user@bnxmail.com');
          expect(body['password'], 'Secret@123');
          return http.Response(
            jsonEncode({
              'success': true,
              'message': 'Two-factor authentication required',
              'data': {
                'status': '2FA_REQUIRED',
                'tempToken': 'temp-jwt-token',
              },
            }),
            200,
          );
        }),
      );

      final outcome = await service.login(
        email: 'user@bnxmail.com',
        password: 'Secret@123',
      );

      expect(outcome.requires2fa, isTrue);
      expect(outcome.challenge?.tempToken, 'temp-jwt-token');
      expect(outcome.challenge?.email, 'user@bnxmail.com');
      expect(outcome.authResult, isNull);
    });

    test('login returns authenticated result when 2FA is disabled', () async {
      final service = BnxTwoFactorApiService(
        baseUrl: 'https://api.bnxmail.com',
        clientFactory: () => MockClient((request) async {
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': 'access-123',
                'refreshToken': 'refresh-456',
                'user': {'email': 'user@bnxmail.com', 'name': 'Test User'},
              },
            }),
            200,
          );
        }),
      );

      final outcome = await service.login(
        email: 'user@bnxmail.com',
        password: 'Secret@123',
      );

      expect(outcome.requires2fa, isFalse);
      expect(outcome.authResult?.accessToken, 'access-123');
      expect(outcome.authResult?.refreshToken, 'refresh-456');
      expect(outcome.authResult?.email, 'user@bnxmail.com');
    });

    test('verifyLogin2fa sends tempToken and code and returns tokens', () async {
      final service = BnxTwoFactorApiService(
        baseUrl: 'https://api.bnxmail.com',
        clientFactory: () => MockClient((request) async {
          expect(request.url.path, '/api/auth/login/2fa');
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['tempToken'], 'temp-jwt-token');
          expect(body['code'], '123456');
          return http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'accessToken': '2fa-access-token',
                'refreshToken': '2fa-refresh-token',
                'user': {'email': 'user@bnxmail.com'},
              },
            }),
            200,
          );
        }),
      );

      final result = await service.verifyLogin2fa(
        tempToken: 'temp-jwt-token',
        code: '123456',
        email: 'user@bnxmail.com',
      );

      expect(result.accessToken, '2fa-access-token');
      expect(result.refreshToken, '2fa-refresh-token');
    });

    test('send2faRecoveryOtp and verify2faRecoveryOtp hit correct endpoints', () async {
      final paths = <String>[];
      final service = BnxTwoFactorApiService(
        baseUrl: 'https://api.bnxmail.com',
        clientFactory: () => MockClient((request) async {
          paths.add(request.url.path);
          if (request.url.path == '/api/auth/login/2fa/send-otp') {
            return http.Response(
              jsonEncode({'success': true, 'message': 'OTP sent'}),
              200,
            );
          }
          if (request.url.path == '/api/auth/login/2fa/verify-otp') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['otp'], '654321');
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'accessToken': 'otp-access',
                  'refreshToken': 'otp-refresh',
                  'user': {'email': 'user@bnxmail.com'},
                },
              }),
              200,
            );
          }
          return http.Response('Not found', 404);
        }),
      );

      final msg = await service.send2faRecoveryOtp(tempToken: 'temp-jwt-token');
      expect(msg, 'OTP sent');
      final result = await service.verify2faRecoveryOtp(
        tempToken: 'temp-jwt-token',
        otp: '654321',
        email: 'user@bnxmail.com',
      );
      expect(result.accessToken, 'otp-access');
      expect(paths, [
        '/api/auth/login/2fa/send-otp',
        '/api/auth/login/2fa/verify-otp',
      ]);
    });

    test('2FA management APIs (setup, verify, disable, enable) work correctly', () async {
      final called = <String>[];
      final service = BnxTwoFactorApiService(
        baseUrl: 'https://api.bnxmail.com',
        clientFactory: () => MockClient((request) async {
          called.add(request.url.path);
          expect(request.headers['Authorization'], 'Bearer jwt-access');
          if (request.url.path == '/api/users/2fa/setup') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'secret': 'BASE32SECRET',
                  'qrCodeUrl': 'data:image/png;base64,...',
                  'otpauthUri': 'otpauth://totp/BNX',
                },
              }),
              200,
            );
          }
          if (request.url.path == '/api/users/2fa/verify') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'recoveryCodes': ['AAAA-BBBB', 'CCCC-DDDD'],
                },
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'success': true}), 200);
        }),
      );

      final setup = await service.initiateSetup(accessToken: 'jwt-access');
      expect(setup.secret, 'BASE32SECRET');

      final codes = await service.verifyAndEnable2fa(
        accessToken: 'jwt-access',
        code: '123456',
      );
      expect(codes, ['AAAA-BBBB', 'CCCC-DDDD']);

      await service.disable2fa(accessToken: 'jwt-access', code: '123456');
      await service.reEnable2fa(accessToken: 'jwt-access');

      expect(called, [
        '/api/users/2fa/setup',
        '/api/users/2fa/verify',
        '/api/users/2fa/disable',
        '/api/users/2fa/enable',
      ]);
    });
  });
}
