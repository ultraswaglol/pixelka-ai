import 'package:material_ui/material_ui.dart';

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

class StopButton extends StatelessWidget {
  final VoidCallback onPressed;

  const StopButton({
    super.key,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return CircleAvatar(
      radius: 24,
      backgroundColor: theme.colorScheme.errorContainer,
      child: IconButton(
        icon: const Icon(Icons.stop_rounded),
        color: theme.colorScheme.onErrorContainer,
        onPressed: onPressed,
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

enum _AttachmentType { image, file }

class AttachmentButton extends StatelessWidget {
  final VoidCallback onPickImage;
  final VoidCallback onPickFile;
  final bool isDisabled;

  const AttachmentButton({
    super.key,
    required this.onPickImage,
    required this.onPickFile,
    this.isDisabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopupMenuButton<_AttachmentType>(
      enabled: !isDisabled,
      tooltip: 'Прикрепить',
      position: PopupMenuPosition.over,
      offset: const Offset(0, -110),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      icon: Icon(
        Icons.add_circle_outline_rounded,
        size: 28,
        color: isDisabled
            ? theme.colorScheme.onSurfaceVariant.withAlpha(100)
            : theme.colorScheme.onSurfaceVariant,
      ),
      onSelected: (type) {
        switch (type) {
          case _AttachmentType.image:
            onPickImage();
          case _AttachmentType.file:
            onPickFile();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _AttachmentType.image,
          child: Row(
            children: [
              Icon(Icons.image_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              const Text('Изображение'),
            ],
          ),
        ),
        PopupMenuItem(
          value: _AttachmentType.file,
          child: Row(
            children: [
              Icon(Icons.description_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              const Text('Файл / Документ'),
            ],
          ),
        ),
      ],
    );
  }
}