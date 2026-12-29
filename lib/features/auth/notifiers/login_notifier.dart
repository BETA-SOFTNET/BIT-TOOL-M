import 'package:flutter/material.dart';

import '../../../bnx_2fa_export/bnx_2fa_export.dart';
import '../../manage_account/core/network/api_exception.dart';
import '../../manage_account/data/repositories/auth_repository.dart';
import '../../manage_account/models/user_model.dart';

class LoginState {
  final bool isLoading;
  final String? emailError;
  final String? passwordError;
  final String? generalError;
  final bool staySignedIn;
  final UserModel? user;
  final BnxTwoFactorChallenge? twoFactorChallenge;

  LoginState({
    this.isLoading = false,
    this.emailError,
    this.passwordError,
    this.generalError,
    this.staySignedIn = true,
    this.user,
    this.twoFactorChallenge,
  });

  LoginState copyWith({
    bool? isLoading,
    String? emailError,
    String? passwordError,
    String? generalError,
    bool? staySignedIn,
    UserModel? user,
    bool clearUser = false,
    BnxTwoFactorChallenge? twoFactorChallenge,
    bool clearTwoFactorChallenge = false,
  }) {
    return LoginState(
      isLoading: isLoading ?? this.isLoading,
      emailError: emailError,
      passwordError: passwordError,
      generalError: generalError,
      staySignedIn: staySignedIn ?? this.staySignedIn,
      user: clearUser ? null : (user ?? this.user),
      twoFactorChallenge: clearTwoFactorChallenge
          ? null
          : (twoFactorChallenge ?? this.twoFactorChallenge),
    );
  }
}

class LoginNotifier extends ValueNotifier<LoginState> {
  LoginNotifier() : super(LoginState());

  UserModel? get authenticatedUser => value.user;
  BnxTwoFactorChallenge? get pendingTwoFactorChallenge =>
      value.twoFactorChallenge;
  BnxTwoFactorApiService get twoFactorService => AuthRepository.twoFactorService;

  void toggleStaySignedIn(bool? value) {
    this.value = this.value.copyWith(staySignedIn: value ?? false);
  }

  void clearTwoFactorChallenge() {
    value = value.copyWith(clearTwoFactorChallenge: true);
  }

  Future<UserModel> completeTwoFactorLogin(BnxTwoFactorAuthResult result) async {
    final user = await AuthRepository.persistAuthenticatedResult(result);
    value = value.copyWith(
      isLoading: false,
      user: user,
      clearTwoFactorChallenge: true,
      generalError: null,
    );
    return user;
  }

  Future<bool> signIn(String email, String password) async {
    // Reset state
    value = value.copyWith(
      isLoading: true,
      generalError: null,
      clearUser: true,
      clearTwoFactorChallenge: true,
    );

    // Basic Validation
    String? emailErr;
    String? passErr;
    bool hasError = false;

    if (email.isEmpty) {
      emailErr = 'Email Address is required';
      hasError = true;
    } else if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email)) {
      emailErr = 'Please enter a valid email address';
      hasError = true;
    }

    if (password.isEmpty) {
      passErr = 'Password is required';
      hasError = true;
    }

    if (hasError) {
      value = value.copyWith(
        isLoading: false,
        emailError: emailErr,
        passwordError: passErr,
      );
      return false;
    }

    try {
      final outcome = await AuthRepository.loginWithTwoFactor(email, password);
      if (outcome.requires2fa && outcome.challenge != null) {
        value = value.copyWith(
          isLoading: false,
          twoFactorChallenge: outcome.challenge,
        );
        return false;
      }

      if (outcome.authResult == null) {
        value = value.copyWith(
          isLoading: false,
          generalError: 'Invalid credentials',
        );
        return false;
      }

      final user = await AuthRepository.persistAuthenticatedResult(
        outcome.authResult!,
      );
      value = value.copyWith(isLoading: false, user: user);
      return true;
    } on BnxTwoFactorException catch (e) {
      value = value.copyWith(isLoading: false, generalError: e.message);
      return false;
    } on ApiException catch (e) {
      value = value.copyWith(isLoading: false, generalError: e.message);
      return false;
    } catch (e, stack) {
      debugPrint('[LOGIN ERROR] Unexpected error during login: $e\n$stack');
      value = value.copyWith(
        isLoading: false,
        generalError: 'Failed to sign in. Please try again.',
      );
      return false;
    }
  }
}
