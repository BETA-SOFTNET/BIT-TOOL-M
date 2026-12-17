import 'package:flutter/material.dart';
import 'pages/login_screen.dart';

/// Entry point for Sign In, delegating directly to the BNX Auth [LoginScreen].
class SignInScreen extends StatelessWidget {
  final String? initialEmail;

  const SignInScreen({super.key, this.initialEmail});

  @override
  Widget build(BuildContext context) {
    return LoginScreen(initialEmail: initialEmail);
  }
}
