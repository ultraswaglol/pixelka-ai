import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/services/auth_service.dart';
import 'web_view_page.dart';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';

class ConsentPage extends StatelessWidget {
  const ConsentPage({super.key});

  void _openUrl(BuildContext context, String url, String title) {
    if (url.isEmpty || url == 'URL_NOT_FOUND') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${AppLocalizations.of(context)!.errorOpeningLink}: URL not configured.'),
            backgroundColor: Colors.red),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => WebViewPage(url: url, title: title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    // ИСПОЛЬЗУЕМ AppConfig
    final tosUrl = AppConfig.tosUrl;
    final privacyUrl = AppConfig.privacyUrl;

    return Scaffold(
      body: ResponsiveCenter(
        maxWidth: 600,
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.policy_outlined,
                size: 80, color: theme.colorScheme.primary),
            const SizedBox(height: 24),
            Text(
              l10n.consentTitle,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(color: theme.colorScheme.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            RichText(
              textAlign: TextAlign.center,
              text: TextSpan(
                style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurface.withAlpha(178)),
                children: <TextSpan>[
                  TextSpan(text: l10n.consentMessagePart1),
                  TextSpan(
                    text: l10n.termsOfServiceLinkText,
                    style: TextStyle(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () {
                        _openUrl(context, tosUrl, l10n.termsOfServiceLinkText);
                      },
                  ),
                  TextSpan(text: l10n.consentMessagePart2),
                  TextSpan(
                    text: l10n.privacyPolicyLinkText,
                    style: TextStyle(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline),
                    recognizer: TapGestureRecognizer()
                      ..onTap = () {
                        _openUrl(
                            context, privacyUrl, l10n.privacyPolicyLinkText);
                      },
                  ),
                  TextSpan(text: l10n.consentMessagePart3),
                ],
              ),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                minimumSize: const Size(double.infinity, 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              ),
              onPressed: () {
                context.read<AuthService>().acceptTerms();
              },
              child: Text(l10n.consentAccept),
            ),
          ],
        ),
      ),
    );
  }
}
