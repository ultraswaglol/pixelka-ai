import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14.0),
        child: Text(
          _formatDate(context).toUpperCase(),
          style: TextStyle(
            color: isDark ? const Color(0xFF747482) : const Color(0xFF86869A),
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
          ),
        ),
      ),
    );
  }
}
