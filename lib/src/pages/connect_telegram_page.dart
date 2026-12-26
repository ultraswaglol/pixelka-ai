import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';

class ConnectTelegramPage extends StatelessWidget {
  final String connectionCode;
  final VoidCallback onConnected;
  final VoidCallback onSkipped;

  const ConnectTelegramPage({
    super.key,
    required this.connectionCode,
    required this.onConnected,
    required this.onSkipped,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      body: ResponsiveCenter(
        maxWidth: 600,
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.send_to_mobile,
                size: 80, color: theme.colorScheme.primary),
            const SizedBox(height: 24),
            Text(
              l10n.connectAccountTitle,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(color: theme.colorScheme.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              l10n.connectAccountSubtitle,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: theme.colorScheme.onSurface.withAlpha(178)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            GestureDetector(
              onTap: () {
                final command = '/connect $connectionCode';
                Clipboard.setData(ClipboardData(text: command));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.commandCopied)),
                );
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '/connect $connectionCode',
                      style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onSurface),
                    ),
                    const SizedBox(width: 16),
                    Icon(Icons.copy,
                        size: 20,
                        color: theme.colorScheme.onSurface.withAlpha(178)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              ),
              onPressed: onConnected,
              child: Text(l10n.commandSentContinue),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: onSkipped,
              child: Text(
                l10n.skip,
                style: TextStyle(
                    color: theme.colorScheme.onSurface.withAlpha(178)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
