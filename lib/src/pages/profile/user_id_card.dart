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

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardHeader(
            icon: Icons.person_outline_rounded,
            title: l10n.yourAppId,
          ),
          const SizedBox(height: 10),
          Text(
            l10n.yourAppIdSubtitle,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          CopyableField(content: userId ?? l10n.loading),
        ],
      ),
    );
  }
}
