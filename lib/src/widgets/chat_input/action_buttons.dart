import 'package:flutter/material.dart';

class SendButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isDisabled;

  const SendButton({
    super.key,
    required this.onPressed,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bgColor = isDisabled
        ? theme.colorScheme.surfaceContainerHighest
        : theme.colorScheme.primary;

    final iconColor = isDisabled
        ? theme.colorScheme.onSurfaceVariant.withAlpha(100)
        : theme.colorScheme.onPrimary;

    return CircleAvatar(
      radius: 24,
      backgroundColor: bgColor,
      child: IconButton(
        icon: const Icon(Icons.arrow_upward_rounded),
        color: iconColor,
        onPressed: isDisabled ? null : onPressed,
      ),
    );
  }
}

class RecordButton extends StatelessWidget {
  final bool isRecording;
  final bool isCancelling;
  final GestureLongPressStartCallback? onLongPressStart;
  final GestureLongPressEndCallback? onLongPressEnd;
  final GestureLongPressMoveUpdateCallback? onLongPressMoveUpdate;
  final VoidCallback? onTap;

  const RecordButton({
    super.key,
    required this.isRecording,
    required this.isCancelling,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.onLongPressMoveUpdate,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    Color backgroundColor;
    if (isRecording && isCancelling) {
      backgroundColor = theme.colorScheme.surfaceContainerHighest;
    } else if (isRecording) {
      backgroundColor = theme.colorScheme.error;
    } else {
      backgroundColor = theme.colorScheme.primary;
    }

    final iconColor = isRecording && isCancelling
        ? theme.colorScheme.onErrorContainer
        : theme.colorScheme.onPrimary;

    return GestureDetector(
      onLongPressStart: onLongPressStart,
      onLongPressEnd: onLongPressEnd,
      onLongPressMoveUpdate: onLongPressMoveUpdate,
      onTap: onTap,
      child: CircleAvatar(
        radius: 24,
        backgroundColor: backgroundColor,
        child: Icon(
          isRecording && isCancelling
              ? Icons.delete_outline
              : Icons.mic_rounded,
          color: iconColor,
        ),
      ),
    );
  }
}

class AttachmentButton extends StatelessWidget {
  final VoidCallback onPressed;
  const AttachmentButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
      onPressed: onPressed,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }
}
