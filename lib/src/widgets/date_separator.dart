import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ai_chat/l10n/app_localizations.dart';

class DateSeparator extends StatelessWidget {
  final DateTime date;

  const DateSeparator({super.key, required this.date});

  String _formatDate(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final locale = Localizations.localeOf(context).languageCode;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateToFormat = DateTime(date.year, date.month, date.day);

    if (dateToFormat == today) {
      return l10n.today;
    } else if (dateToFormat == yesterday) {
      return l10n.yesterday;
    } else if (date.year == now.year) {
      return DateFormat.MMMMd(locale).format(date);
    } else {
      return DateFormat.yMMMMd(locale).format(date);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12.0),
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withAlpha(128),
          borderRadius: BorderRadius.circular(12.0),
        ),
        child: Text(
          _formatDate(context),
          style: TextStyle(
            color: theme.colorScheme.onSurface.withAlpha(178),
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
