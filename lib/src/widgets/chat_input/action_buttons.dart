import 'package:ai_chat/src/widgets/obsidian_surface.dart';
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
    final isDark = theme.brightness == Brightness.dark;

    if (isDisabled) {
      return SizedBox(
        width: 40,
        height: 40,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: theme.colorScheme.surfaceContainerHighest,
          ),
          child: Icon(
            Icons.arrow_upward_rounded,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant.withAlpha(100),
          ),
        ),
      );
    }

    return SizedBox(
      width: 40,
      height: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? const [
                    ObsidianColors.primaryGradTop,
                    ObsidianColors.primary,
                  ]
                : const [
                    ObsidianColors.primaryGradTop,
                    ObsidianColors.primaryDeep,
                  ],
          ),
          border: Border.all(
            color: Colors.white.withAlpha(isDark ? 90 : 50),
            width: 0.7,
          ),
          boxShadow: [
            BoxShadow(
              color: ObsidianColors.primary.withAlpha(isDark ? 105 : 90),
              blurRadius: 14,
              offset: Offset(0, isDark ? 0 : 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: const Icon(
              Icons.arrow_upward_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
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

    return SizedBox(
      width: 40,
      height: 40,
      child: Material(
        color: theme.colorScheme.errorContainer,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Icon(
            Icons.stop_rounded,
            size: 20,
            color: theme.colorScheme.onErrorContainer,
          ),
        ),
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
  final VoidCallback? onLongPressCancel;
  final VoidCallback? onTap;

  const RecordButton({
    super.key,
    required this.isRecording,
    required this.isCancelling,
    this.onLongPressStart,
    this.onLongPressEnd,
    this.onLongPressMoveUpdate,
    this.onLongPressCancel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bool isDefaultIdle = !isRecording;
    Color? solidColor;
    if (isRecording && isCancelling) {
      solidColor = theme.colorScheme.surfaceContainerHighest;
    } else if (isRecording) {
      solidColor = theme.colorScheme.error;
    }

    final iconColor = isRecording && isCancelling
        ? theme.colorScheme.onErrorContainer
        : Colors.white;

    return GestureDetector(
      onLongPressStart: onLongPressStart,
      onLongPressEnd: onLongPressEnd,
      onLongPressMoveUpdate: onLongPressMoveUpdate,
      onLongPressCancel: onLongPressCancel,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: solidColor,
          gradient: isDefaultIdle
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? const [
                          ObsidianColors.primaryGradTop,
                          ObsidianColors.primary,
                        ]
                      : const [
                          ObsidianColors.primaryGradTop,
                          ObsidianColors.primaryDeep,
                        ],
                )
              : null,
          border: isDefaultIdle
              ? Border.all(
                  color: Colors.white.withAlpha(isDark ? 90 : 50),
                  width: 0.7,
                )
              : null,
          boxShadow: isDefaultIdle
              ? [
                  BoxShadow(
                    color: ObsidianColors.primary.withAlpha(isDark ? 105 : 90),
                    blurRadius: 14,
                    offset: Offset(0, isDark ? 0 : 4),
                  ),
                ]
              : null,
        ),
        child: Icon(
          isRecording && isCancelling
              ? Icons.delete_outline_rounded
              : Icons.mic_none_rounded,
          size: 21,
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
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = isDark
        ? const Color(0xFFB8B8C6)
        : const Color(0xFF5C5C70);

    return PopupMenuButton<_AttachmentType>(
      enabled: !isDisabled,
      tooltip: 'Прикрепить',
      position: PopupMenuPosition.over,
      offset: const Offset(0, -110),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      padding: EdgeInsets.zero,
      child: SizedBox(
        width: 36,
        height: 36,
        child: Icon(
          Icons.add_rounded,
          size: 23,
          color: isDisabled ? iconColor.withAlpha(90) : iconColor,
        ),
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
