import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart' as provider;
import '../../../bnx_2fa_export/bnx_2fa_export.dart';
import '../../../core/models/user_model.dart' as core_user;
import '../../../core/providers/auth_provider.dart' as app_auth;
import '../../manage_account/core/network/token_service.dart';
import '../../manage_account/data/providers/account_provider.dart';
import '../../manage_account/data/repositories/user_repository.dart';
import '../../storage/data/providers/storage_provider.dart';
import '../widgets/bnx_auth_widgets.dart';
import '../notifiers/login_notifier.dart';
import '../notifiers/auth_notifier.dart';
import 'business_onboarding_screen.dart';
import 'forgot_password_screen.dart';
import 'register_account_type_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  final String? initialEmail;
  const LoginScreen({super.key, this.initialEmail});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with TickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _loginNotifier = LoginNotifier();
  bool _staySignedIn = false;
  bool _obscurePassword = true;
  bool _isTransitioning = false;

  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _logoSlideAnimation;
  late Animation<Offset> _cardSlideAnimation;

  @override
  void initState() {
    super.initState();
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!;
    }
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );

    _logoSlideAnimation =
        Tween<Offset>(begin: const Offset(0, -0.5), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutBack),
        );

    _cardSlideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutQuart),
        );

    _fadeController.forward();
    _slideController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _loginNotifier.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  void _handleSignIn() async {
    if (_isTransitioning || _loginNotifier.value.isLoading) return;
    FocusScope.of(context).unfocus();
    setState(() => _isTransitioning = true);

    var success = await _loginNotifier.signIn(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (!success && _loginNotifier.pendingTwoFactorChallenge != null) {
      final challenge = _loginNotifier.pendingTwoFactorChallenge!;
      if (!mounted) return;
      final authResult = await Navigator.of(context).push<BnxTwoFactorAuthResult>(
        MaterialPageRoute(
          builder: (_) => BnxTwoFactorLoginScreen(
            email: challenge.email,
            tempToken: challenge.tempToken,
            apiService: _loginNotifier.twoFactorService,
            logoAssetPath: 'assets/bnx_mail_logo.png',
          ),
        ),
      );
      if (!mounted) return;
      if (authResult == null) {
        _loginNotifier.clearTwoFactorChallenge();
        setState(() => _isTransitioning = false);
        return;
      }
      try {
        await _loginNotifier.completeTwoFactorLogin(authResult);
        success = true;
      } catch (e) {
        if (!mounted) return;
        setState(() => _isTransitioning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceAll('Exception: ', ''),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }
    }

    if (!success) {
      if (mounted) {
        setState(() => _isTransitioning = false);
      }
      if (mounted && _loginNotifier.value.generalError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_loginNotifier.value.generalError!),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      return;
    }

    if (mounted) {
      final user = _loginNotifier.authenticatedUser;
      final newEmail =
          (user != null && user.email.trim().isNotEmpty
                  ? user.email
                  : _emailController.text)
              .trim()
              .toLowerCase();

      // Ensure AuthStorage is synced with the newly saved token before fetchCurrentUser
      String? latestToken;
      try {
        final authProv = provider.Provider.of<app_auth.AuthProvider>(
          context,
          listen: false,
        );
        latestToken = await TokenService.getAccessToken();
        if (latestToken != null && latestToken.isNotEmpty) {
          await authProv.authStorage.saveToken(latestToken);
        }
      } catch (_) {}

      // Instantly set logged in state
      ref.read(authProvider.notifier).login();

      // Sync newly signed-in account into multi-account state
      try {
        await ref.read(accountsProvider.notifier).syncWithUser(
              email: newEmail,
              name: user?.name ?? '',
              avatarUrl: user?.avatarUrl,
              accountType: user?.accountType,
              token: latestToken,
            );
      } catch (_) {}

      // Update storage quota context to the new account
      try {
        ref.read(storageQuotaProvider.notifier).onAccountSwitched(newEmail);
      } catch (_) {}

      // FAST PATH: Determine if onboarding is required.
      // Onboarding applies ONLY to BUSINESS accounts, and ONLY ONCE!
      final rawAccountType = user?.accountType?.toUpperCase();
      bool isBusiness = false;

      if (rawAccountType != null && rawAccountType.isNotEmpty) {
        isBusiness = (rawAccountType == 'BUSINESS');
      } else {
        // Check local cached settings first before making any network calls
        final localSettings = await TokenService.getUserSettings(newEmail);
        final cachedType = localSettings?['accountType']?.toString().toUpperCase() ??
            localSettings?['mode']?.toString().toUpperCase();
        if (cachedType != null && cachedType.isNotEmpty) {
          isBusiness = (cachedType == 'BUSINESS');
        } else {
          // Fallback with a short timeout so login never hangs
          try {
            final profile = await UserRepository.getProfile(email: newEmail).timeout(
              const Duration(milliseconds: 1200),
            );
            isBusiness = (profile?.accountType?.toUpperCase() == 'BUSINESS');
          } catch (_) {}
        }
      }

      if (isBusiness) {
        // Check local store first (instantaneous)
        bool alreadyOnboarded = await TokenService.isBusinessOnboardingCompleted(newEmail);
        if (!alreadyOnboarded && newEmail.contains('@')) {
          alreadyOnboarded = await TokenService.isBusinessOnboardingCompleted(
            newEmail.split('@').first,
          );
        }

        if (!alreadyOnboarded) {
          // Quick remote fallback with timeout so login never hangs
          try {
            alreadyOnboarded = await UserRepository.isBusinessAccountOnboarded(newEmail)
                .timeout(const Duration(milliseconds: 1500));
          } catch (_) {}
        }

        if (!alreadyOnboarded && mounted) {
          final onboardResult = await Navigator.of(context).push<bool>(
            MaterialPageRoute(
              builder: (_) => BusinessOnboardingScreen(
                initialData: {'email': newEmail},
              ),
            ),
          );
          if (mounted) {
            try {
              final authProv = provider.Provider.of<app_auth.AuthProvider>(
                context,
                listen: false,
              );
              if (newEmail.isNotEmpty) {
                authProv.setAuthenticatedUser(
                  core_user.UserModel(
                    id: 0,
                    email: newEmail,
                    fullName: user?.name,
                    accountType: user?.accountType,
                    profilePictureUrl: user?.avatarUrl,
                    phoneNumber: user?.phone,
                    recoveryEmail: user?.recoveryEmail,
                  ),
                );
              }
              authProv.refreshUserSilently();
            } catch (_) {}
            if (mounted && Navigator.of(context).canPop()) {
              Navigator.of(context).pop(onboardResult ?? true);
            }
          }
          return;
        }
      }

      if (mounted) {
        try {
          final authProv = provider.Provider.of<app_auth.AuthProvider>(
            context,
            listen: false,
          );
          if (newEmail.isNotEmpty) {
            authProv.setAuthenticatedUser(
              core_user.UserModel(
                id: 0,
                email: newEmail,
                fullName: user?.name,
                accountType: user?.accountType,
                profilePictureUrl: user?.avatarUrl,
                phoneNumber: user?.phone,
                recoveryEmail: user?.recoveryEmail,
              ),
            );
          }
          authProv.refreshUserSilently();
        } catch (_) {}
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop(true);
        }
      }
    }
  }

  void _openForgotPassword(BuildContext context) {
    final identifier = _emailController.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ForgotPasswordScreen(
          initialIdentifier: identifier.isNotEmpty ? identifier : null,
        ),
      ),
    );
  }

  Future<void> _openRegister(BuildContext context) async {
    final registered = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const RegisterAccountTypeScreen(),
      ),
    );
    if (registered == true && context.mounted) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 520;

    return BnxAuthScaffold(
      maxWidth: 430,
      cardPadding: EdgeInsets.fromLTRB(
        isCompact ? 22 : 38,
        isCompact ? 30 : 40,
        isCompact ? 22 : 38,
        isCompact ? 26 : 34,
      ),
      onBack: canPop ? () => Navigator.of(context).maybePop() : null,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: SlideTransition(
          position: _cardSlideAnimation,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SlideTransition(
                position: _logoSlideAnimation,
                child: Image.asset(
                  'assets/beta_logo_hd.png',
                  height: 48,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Sign in to B2Auth',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: isCompact ? 24 : 26,
                  fontWeight: FontWeight.w800,
                  color: BnxAuthPalette.textPrimary,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Use your BETA Account',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: BnxAuthPalette.textSecondary,
                ),
              ),
              ValueListenableBuilder<LoginState>(
                valueListenable: _loginNotifier,
                builder: (context, state, child) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (state.generalError != null) ...[
                        const SizedBox(height: 18),
                        BnxInlineErrorBanner(message: state.generalError!),
                      ],
                      const SizedBox(height: 26),
                      Text(
                        'Email Address',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: BnxAuthPalette.inputFill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: state.emailError != null
                                ? const Color(0xFFEF4444)
                                : BnxAuthPalette.inputBorder,
                            width: 1.2,
                          ),
                        ),
                        child: TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: BnxAuthPalette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'you@bnxmail.com',
                            hintStyle: GoogleFonts.inter(
                              fontSize: 13.5,
                              color: const Color(0xFF94A3B8),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                          ),
                          onSubmitted: (_) => _handleSignIn(),
                        ),
                      ),
                      if (state.emailError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Text(
                            state.emailError!,
                            style: GoogleFonts.inter(
                              color: const Color(0xFFEF4444),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        'Password',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: BnxAuthPalette.inputFill,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: state.passwordError != null
                                ? const Color(0xFFEF4444)
                                : BnxAuthPalette.inputBorder,
                            width: 1.2,
                          ),
                        ),
                        child: TextField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textAlignVertical: TextAlignVertical.center,
                          autofillHints: const [AutofillHints.password],
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: BnxAuthPalette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '••••••••',
                            hintStyle: GoogleFonts.inter(
                              fontSize: 13.5,
                              color: const Color(0xFF94A3B8),
                              letterSpacing: 2,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.fromLTRB(
                              14,
                              14,
                              8,
                              14,
                            ),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? 'Show password'
                                  : 'Hide password',
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: BnxAuthPalette.textSecondary,
                                size: 19,
                              ),
                            ),
                          ),
                          onSubmitted: (_) => _handleSignIn(),
                        ),
                      ),
                      if (state.passwordError != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(left: 2),
                          child: Text(
                            state.passwordError!,
                            style: GoogleFonts.inter(
                              color: const Color(0xFFEF4444),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(
                                  () => _staySignedIn = !_staySignedIn,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 16,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        color: _staySignedIn
                                            ? BnxAuthPalette.indigo
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: _staySignedIn
                                              ? BnxAuthPalette.indigo
                                              : const Color(0xFFCBD5E1),
                                          width: 1.4,
                                        ),
                                      ),
                                      child: _staySignedIn
                                          ? const Icon(
                                              Icons.check,
                                              size: 11,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        'Stay signed in',
                                        style: GoogleFonts.inter(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: const Color(0xFF475569),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openForgotPassword(context),
                                child: Text(
                                  'Forgot password?',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: BnxAuthPalette.indigo,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      BnxAuthGradientButton(
                        label: 'Sign In',
                        isLoading: state.isLoading || _isTransitioning,
                        enabled: !(state.isLoading || _isTransitioning),
                        onPressed: _handleSignIn,
                      ),
                      const SizedBox(height: 24),
                      const Divider(height: 1, color: Color(0xFFF1F5F9)),
                      const SizedBox(height: 18),
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 4,
                          children: [
                            Text(
                              "Don't have an account? ",
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: BnxAuthPalette.textSecondary,
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _openRegister(context),
                                child: Text(
                                  'Create one for free',
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: BnxAuthPalette.indigo,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
