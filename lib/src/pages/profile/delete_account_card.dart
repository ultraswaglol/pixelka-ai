import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/pages/legal_document_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

class LegalAndAccountCard extends StatefulWidget {
  const LegalAndAccountCard({super.key});

  @override
  State<LegalAndAccountCard> createState() => _LegalAndAccountCardState();
}

class _LegalAndAccountCardState extends State<LegalAndAccountCard> {
  bool _deleting = false;

  Future<void> _confirmAndDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить аккаунт и данные?'),
        content: const Text(
          'Будут безвозвратно удалены история чатов, память, списки, напоминания, расходы и привязка к Telegram. Это действие нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    final err = await context.read<AuthService>().deleteAccount();
    if (!mounted) return;
    setState(() => _deleting = false);

    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Аккаунт и все данные удалены.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final errorColor = theme.colorScheme.error;

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardHeader(
            icon: Icons.policy_outlined,
            title: 'Правовая информация и данные',
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.description_outlined, size: 18),
            label: const Text('Пользовательское соглашение'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: theme.brightness == Brightness.dark
                  ? Colors.black
                  : Colors.white,
              side: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? const Color(0x28FFFFFF)
                    : const Color(0x2018182A),
                width: 0.9,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15.0),
              ),
            ),
            onPressed: () =>
                LegalDocumentPage.show(context, LegalDocumentType.terms),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.privacy_tip_outlined, size: 18),
            label: const Text('Политика конфиденциальности'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: theme.brightness == Brightness.dark
                  ? Colors.black
                  : Colors.white,
              side: BorderSide(
                color: theme.brightness == Brightness.dark
                    ? const Color(0x28FFFFFF)
                    : const Color(0x2018182A),
                width: 0.9,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15.0),
              ),
            ),
            onPressed: () =>
                LegalDocumentPage.show(context, LegalDocumentType.privacy),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: _deleting
                ? SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: errorColor,
                    ),
                  )
                : Icon(Icons.delete_forever_rounded, size: 19, color: errorColor),
            label: Text(
              _deleting ? 'Удаление...' : 'Удалить аккаунт и данные',
              style: TextStyle(color: errorColor),
            ),
            onPressed: _deleting ? null : _confirmAndDelete,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(42),
              backgroundColor: theme.brightness == Brightness.dark
                  ? Colors.black
                  : Colors.white,
              side: BorderSide(color: errorColor.withAlpha(150), width: 0.9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15.0),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
