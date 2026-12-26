import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class RecordingIndicator extends StatelessWidget {
  final bool isCancelling;
  final Duration recordDuration;
  final bool showSwipeText;

  const RecordingIndicator({
    super.key,
    required this.isCancelling,
    required this.recordDuration,
    this.showSwipeText = true,
  });

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Row(
      children: [
        const SizedBox(width: 16),
        Icon(
          Icons.mic,
          color: isCancelling
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.error,
          size: 20,
        ),
        const SizedBox(width: 8),
        Text(
          _formatDuration(recordDuration),
          style: TextStyle(fontSize: 16, color: theme.colorScheme.onSurface),
        ),
        if (showSwipeText)
          Expanded(
            child: Text(
              isCancelling ? l10n.cancelRecording : l10n.swipeToCancel,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isCancelling
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.clip,
              maxLines: 1,
            ),
          ),
      ],
    );
  }
}
