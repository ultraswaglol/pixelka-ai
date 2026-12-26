import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

class UserIdCard extends StatelessWidget {
  const UserIdCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final userId = context.select((AuthService auth) => auth.userId);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18.0),
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary.withAlpha(77),
            theme.colorScheme.secondary.withAlpha(77),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(26),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(2.0),
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.0),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardHeader(
                  icon: Icons.person_outline_rounded,
                  title: l10n.yourAppId,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.yourAppIdSubtitle,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                CopyableField(content: userId ?? l10n.loading),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
