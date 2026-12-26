import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/services/auth_service.dart';
import 'legal_document_page.dart';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';

class ConsentPage extends StatelessWidget {
  const ConsentPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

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
                        LegalDocumentPage.show(
                            context, LegalDocumentType.terms);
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
                        LegalDocumentPage.show(
                            context, LegalDocumentType.privacy);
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
