import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ai_chat/l10n/app_localizations.dart';

Future<void> launchUrlHelper(BuildContext context, String? urlString) async {
  final l10n = AppLocalizations.of(context)!;
  final theme = Theme.of(context);
  final scaffoldMessenger = ScaffoldMessenger.of(context);

  if (urlString == null || urlString.isEmpty) {
    scaffoldMessenger.showSnackBar(
      SnackBar(
          content: Text(l10n.errorLinkEmpty),
          backgroundColor: theme.colorScheme.error),
    );
    return;
  }
  debugPrint("Attempting to launch URL: $urlString");

  final Uri url = Uri.parse(urlString);
  try {
    bool canLaunch = await canLaunchUrl(url);
    if (canLaunch) {
      bool launched =
          await launchUrl(url, mode: LaunchMode.externalApplication);

      if (!launched) {
        await launchUrl(url, mode: LaunchMode.platformDefault);
      }
    } else {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  } catch (e) {
    debugPrint("Error launching URL: $e");
    if (context.mounted) {
      scaffoldMessenger.showSnackBar(
        SnackBar(
            content: Text('${l10n.errorOpeningLink}: $e'),
            backgroundColor: theme.colorScheme.error),
      );
    }
  }
}
