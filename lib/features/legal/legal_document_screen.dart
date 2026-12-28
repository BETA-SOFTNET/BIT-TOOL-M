import 'package:flutter/material.dart';

enum LegalDocumentType {
  privacyPolicy,
  termsAndConditions,
}

class LegalDocumentScreen extends StatelessWidget {
  final LegalDocumentType type;
  final VoidCallback onBackToHome;
  final VoidCallback onSwitchDocument;

  const LegalDocumentScreen({
    super.key,
    required this.type,
    required this.onBackToHome,
    required this.onSwitchDocument,
  });

  const LegalDocumentScreen.privacyPolicy({
    Key? key,
    required VoidCallback onBackToHome,
    required VoidCallback onSwitchDocument,
  }) : this(
          key: key,
          type: LegalDocumentType.privacyPolicy,
          onBackToHome: onBackToHome,
          onSwitchDocument: onSwitchDocument,
        );

  const LegalDocumentScreen.termsAndConditions({
    Key? key,
    required VoidCallback onBackToHome,
    required VoidCallback onSwitchDocument,
  }) : this(
          key: key,
          type: LegalDocumentType.termsAndConditions,
          onBackToHome: onBackToHome,
          onSwitchDocument: onSwitchDocument,
        );

  bool get _isPrivacy => type == LegalDocumentType.privacyPolicy;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMobile = MediaQuery.of(context).size.width < 700;

    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final headingColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final bodyColor =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final mutedColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final badgeBg = _isPrivacy
        ? (isDark
            ? const Color(0xFF1E3A8A).withValues(alpha: 0.35)
            : const Color(0xFFEFF6FF))
        : (isDark
            ? const Color(0xFF4C1D95).withValues(alpha: 0.35)
            : const Color(0xFFF5F3FF));
    final badgeColor = _isPrivacy
        ? (isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB))
        : (isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED));

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 4 : 16,
        isMobile ? 8 : 12,
        isMobile ? 4 : 16,
        MediaQuery.of(context).size.width < 900 ? 96 : (isMobile ? 8 : 12),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top action bar: Back to Home + Switch Legal Doc
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    InkWell(
                      onTap: onBackToHome,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.arrow_back_rounded,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFFCBD5E1)
                                  : const Color(0xFF334155),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Back to Home',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? const Color(0xFFCBD5E1)
                                    : const Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: onSwitchDocument,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _isPrivacy
                                  ? Icons.description_outlined
                                  : Icons.verified_user_outlined,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFF60A5FA)
                                  : const Color(0xFF1D4ED8),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isPrivacy
                                  ? 'Terms & Conditions'
                                  : 'Privacy Policy',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF60A5FA)
                                    : const Color(0xFF1D4ED8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Main Document Card
              Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: EdgeInsets.all(isMobile ? 20 : 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badge pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isPrivacy
                                ? Icons.verified_user_outlined
                                : Icons.description_outlined,
                            size: 14,
                            color: badgeColor,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _isPrivacy ? 'Legal & Privacy' : 'Legal & Terms',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: badgeColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Title & Last updated
                    Text(
                      _isPrivacy ? 'Privacy Policy' : 'Terms & Conditions',
                      style: TextStyle(
                        fontSize: isMobile ? 24 : 28,
                        fontWeight: FontWeight.w800,
                        color: headingColor,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Last updated: December 17, 2026 • BETA Softnet Pvt Ltd',
                      style: TextStyle(
                        fontSize: 13,
                        color: mutedColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Divider(height: 1, color: borderColor),
                    const SizedBox(height: 22),

                    if (_isPrivacy) ...[
                      _buildSectionTitle('1. Introduction', headingColor),
                      _buildRichParagraph(
                        [
                          const TextSpan(
                            text:
                                'Welcome to BitTool, a productivity application developed and operated by ',
                          ),
                          TextSpan(
                            text: 'BETA Softnet Pvt Ltd',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: headingColor,
                            ),
                          ),
                          const TextSpan(
                            text:
                                ' (with offices in Tiruvallur and Vellore, Tamil Nadu, India). We are committed to protecting your privacy and ensuring that your personal information is handled in a safe and responsible manner.',
                          ),
                        ],
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '2. Information We Collect', headingColor),
                      _buildParagraph(
                        'Depending on the features you use within BitTool (such as Calculator, Calendar, Notes, Contacts, Weather, and Keyboard), we may process:',
                        bodyColor,
                      ),
                      const SizedBox(height: 10),
                      _buildLabeledBullet(
                        'Account Information: ',
                        'Name, email address, and authentication tokens when you sign in.',
                        headingColor,
                        bodyColor,
                      ),
                      _buildLabeledBullet(
                        'User Content: ',
                        'Notes, calendar events, contacts, and preferences you create or store in the app.',
                        headingColor,
                        bodyColor,
                      ),
                      _buildLabeledBullet(
                        'Location Data: ',
                        'Approximate or city-level location when you use the Weather tool to fetch local forecasts.',
                        headingColor,
                        bodyColor,
                      ),
                      _buildLabeledBullet(
                        'Device & Usage Data: ',
                        'Theme preferences, language settings, and basic diagnostic logs to keep the app reliable.',
                        headingColor,
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '3. How We Use Your Information', headingColor),
                      _buildBullet(
                        'To provide, maintain, and improve BitTool\'s core features and services.',
                        bodyColor,
                      ),
                      _buildBullet(
                        'To sync your notes, contacts, and calendar events across your sessions.',
                        bodyColor,
                      ),
                      _buildBullet(
                        'To personalize your experience, including dark/light mode and regional settings.',
                        bodyColor,
                      ),
                      _buildBullet(
                        'To respond to support requests and ensure platform security.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '4. Data Storage & Security', headingColor),
                      _buildParagraph(
                        'BETA Softnet Pvt Ltd implements industry-standard technical and organizational measures to safeguard your data against unauthorized access, alteration, or disclosure. Certain preferences and cached data may be stored locally in your browser\'s storage for faster performance.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '5. Third-Party Services', headingColor),
                      _buildParagraph(
                        'We do not sell your personal data. We may use trusted third-party APIs (such as weather data providers or authentication services) strictly to deliver requested functionality.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle('6. Your Rights', headingColor),
                      _buildParagraph(
                        'You may access, update, or delete your account data and user content at any time through the app\'s Settings or by contacting BETA Softnet Pvt Ltd directly.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),
                      Divider(height: 1, color: borderColor),
                      const SizedBox(height: 22),

                      _buildSectionTitle('7. Contact Us', headingColor),
                      _buildParagraph(
                        'If you have any questions or concerns about this Privacy Policy, please contact us:',
                        bodyColor,
                      ),
                    ] else ...[
                      _buildSectionTitle(
                          '1. Acceptance of Terms', headingColor),
                      _buildRichParagraph(
                        [
                          const TextSpan(
                            text:
                                'By accessing or using BitTool, you agree to be bound by these Terms & Conditions and our Privacy Policy. BitTool is owned and operated by ',
                          ),
                          TextSpan(
                            text: 'BETA Softnet Pvt Ltd',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: headingColor,
                            ),
                          ),
                          const TextSpan(
                            text:
                                ' (Tiruvallur and Vellore, Tamil Nadu, India). If you do not agree with any part of these terms, please discontinue use of the application.',
                          ),
                        ],
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle('2. Permitted Use', headingColor),
                      _buildParagraph(
                        'You may use BitTool\'s productivity tools—including Calculator, Calendar, Notes, Contacts, Weather, and Keyboard—for lawful personal or business purposes. You agree not to:',
                        bodyColor,
                      ),
                      const SizedBox(height: 10),
                      _buildBullet(
                        'Attempt to reverse-engineer, disrupt, or gain unauthorized access to the service.',
                        bodyColor,
                      ),
                      _buildBullet(
                        'Use the application to store or transmit unlawful, harmful, or infringing content.',
                        bodyColor,
                      ),
                      _buildBullet(
                        'Misrepresent your identity or interfere with other users\' access.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '3. Intellectual Property', headingColor),
                      _buildParagraph(
                        'All software, branding, interface designs, and original content within BitTool are the intellectual property of BETA Softnet Pvt Ltd. You retain ownership of the notes, contacts, and calendar data you create using the application.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '4. Service Availability & Disclaimer', headingColor),
                      _buildParagraph(
                        'BitTool is provided on an "as is" and "as available" basis. While BETA Softnet Pvt Ltd strives to maintain high availability and accuracy (such as weather forecasts and calculation tools), we do not warrant uninterrupted or error-free operation.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '5. Limitation of Liability', headingColor),
                      _buildParagraph(
                        'To the maximum extent permitted by applicable law, BETA Softnet Pvt Ltd shall not be liable for any indirect, incidental, or consequential damages arising from your use of or inability to use BitTool.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),

                      _buildSectionTitle(
                          '6. Governing Law & Jurisdiction', headingColor),
                      _buildParagraph(
                        'These Terms & Conditions are governed by the laws of India. Any disputes arising under these terms shall be subject to the exclusive jurisdiction of the competent courts in Tamil Nadu, India.',
                        bodyColor,
                      ),
                      const SizedBox(height: 22),
                      Divider(height: 1, color: borderColor),
                      const SizedBox(height: 22),

                      _buildSectionTitle('7. Contact Information', headingColor),
                      _buildParagraph(
                        'For questions regarding these Terms & Conditions, please reach out to BETA Softnet Pvt Ltd:',
                        bodyColor,
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Office Cards (Tiruvallur & Vellore)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final stackCards = constraints.maxWidth < 520;
                        final card1 = _buildOfficeCard(
                          title: 'BETA Softnet Pvt Ltd — Tiruvallur',
                          subtitle: 'Tiruvallur, Tamil Nadu, India',
                          isDark: isDark,
                          headingColor: headingColor,
                          mutedColor: mutedColor,
                          borderColor: borderColor,
                        );
                        final card2 = _buildOfficeCard(
                          title: 'BETA Softnet Pvt Ltd — Vellore',
                          subtitle: 'Vellore, Tamil Nadu, India',
                          isDark: isDark,
                          headingColor: headingColor,
                          mutedColor: mutedColor,
                          borderColor: borderColor,
                        );
                        if (stackCards) {
                          return Column(
                            children: [
                              card1,
                              const SizedBox(height: 10),
                              card2,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: card1),
                            const SizedBox(width: 12),
                            Expanded(child: card2),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    // Support Email row
                    Row(
                      children: [
                        Icon(
                          Icons.mail_outline_rounded,
                          size: 16,
                          color: isDark
                              ? const Color(0xFF60A5FA)
                              : const Color(0xFF2563EB),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'support@betasoftnet.com',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: bodyColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, Color headingColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          color: headingColor,
          letterSpacing: -0.2,
        ),
      ),
    );
  }

  Widget _buildParagraph(String text, Color bodyColor) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14,
        height: 1.65,
        color: bodyColor,
      ),
    );
  }

  Widget _buildRichParagraph(List<InlineSpan> spans, Color bodyColor) {
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: 14,
          height: 1.65,
          color: bodyColor,
        ),
        children: spans,
      ),
    );
  }

  Widget _buildBullet(String text, Color bodyColor) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 10),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: bodyColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: bodyColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabeledBullet(
    String label,
    String text,
    Color headingColor,
    Color bodyColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, right: 10),
            child: Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: bodyColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: bodyColor,
                ),
                children: [
                  TextSpan(
                    text: label,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: headingColor,
                    ),
                  ),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfficeCard({
    required String title,
    required String subtitle,
    required bool isDark,
    required Color headingColor,
    required Color mutedColor,
    required Color borderColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 10),
            child: Icon(
              Icons.location_on_outlined,
              size: 16,
              color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: headingColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
