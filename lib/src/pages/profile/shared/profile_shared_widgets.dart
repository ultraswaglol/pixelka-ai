import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ProfileSectionCard extends StatelessWidget {
  final Widget child;
  const ProfileSectionCard({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ObsidianSurface(
      variant: ObsidianVariant.profile,
      borderRadius: BorderRadius.circular(20),
      glowAlignment: const Alignment(-0.7, -1.0),
      padding: const EdgeInsets.all(16.0),
      child: child,
    );
  }
}

class CardHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const CardHeader({super.key, required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iconColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    return Row(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(fontSize: 17.5),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class InfoRow extends StatelessWidget {
  final String title;
  final String value;
  const InfoRow({super.key, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: theme.colorScheme.onSurface,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}

class CopyableField extends StatelessWidget {
  final String content;
  final String? snackbarMessage;

  const CopyableField({
    super.key,
    required this.content,
    this.snackbarMessage,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final fillColor = isDark ? Colors.black : const Color(0xFFFAFBFD);
    final borderColor =
        isDark ? const Color(0x24FFFFFF) : const Color(0x1A18182A);
    final iconColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    return Material(
      color: fillColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Clipboard.setData(ClipboardData(text: content));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(snackbarMessage ?? l10n.copiedToClipboard)),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  content,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13.5,
                    color: theme.colorScheme.onSurface,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.copy_rounded,
                size: 18,
                color: iconColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
