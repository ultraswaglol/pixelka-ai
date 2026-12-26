import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/data/services/settings_service.dart';
import 'package:ai_chat/src/services/audio_recording_service.dart';
import 'package:ai_chat/src/utils/blob/blob_helper.dart';
import 'package:ai_chat/src/utils/clipboard_image/clipboard_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'chat_input/action_buttons.dart';
import 'chat_input/recording_indicator.dart';

class ChatInputArea extends StatefulWidget {
  final bool isBotTyping;

  final Function(String, AppLocalizations) onSendText;
  final Function(String, Uint8List?, String?, AppLocalizations) onSendImage;
  final Function(String?, Uint8List?, String, String?, AppLocalizations)
      onSendFile;
  final Function(String, AppLocalizations) onSendVoice;
  final VoidCallback onStopGeneration;

  final VoidCallback onScrollToBottom;

  const ChatInputArea({
    super.key,
    required this.isBotTyping,
    required this.onSendText,
    required this.onSendImage,
    required this.onSendFile,
    required this.onSendVoice,
    required this.onStopGeneration,
    required this.onScrollToBottom,
  });

  @override
  State<ChatInputArea> createState() => _ChatInputAreaState();
}

class _ChatInputAreaState extends State<ChatInputArea> {
  static const int _maxFileSizeBytes = 20 * 1024 * 1024; // 20 MB
  static const List<String> _allowedFileExtensions = [
    'pdf',
    'docx',
    'doc',
    'txt',
    'md',
    'csv',
    'json',
    'xml',
    'yaml',
    'yml',
    'py',
    'dart',
    'js',
    'ts',
    'html',
    'css',
    'c',
    'cpp',
    'h',
    'java',
    'kt',
    'rs',
    'go',
    'sh',
    'sql',
    'log',
    'rtf',
    'zip',
  ];

  final TextEditingController _textController = TextEditingController();
  final AudioRecordingService _audioService = AudioRecordingService();

  XFile? _pickedImageFile;
  Uint8List? _pickedImageBytes;
  PlatformFile? _pickedFile;
  Uint8List? _pickedFileBytes;
  int? _pickedFileSize;
  bool _isCancellingAudio = false;
  bool _isHoldRecording = false;

  bool get _isDesktopOrWeb =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    _textController.addListener(() => setState(() {}));
    _audioService.stateNotifier.addListener(_onAudioStateChanged);
  }

  void _onAudioStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _textController.dispose();
    _audioService.dispose();
    super.dispose();
  }

  Future<void> _handlePaste() async {
    if (!widget.isBotTyping) {
      final pasted = await readClipboardImage();
      if (pasted != null) {
        if (mounted) {
          setState(() {
            _pickedImageFile = XFile(pasted.path);
            _pickedImageBytes = pasted.bytes;
            _pickedFile = null;
            _pickedFileBytes = null;
            _pickedFileSize = null;
          });
        }
        return;
      }
    }

    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;

    final value = _textController.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final newText = value.text.replaceRange(start, end, text);
    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  void _handleSendPressed() {
    if (widget.isBotTyping) {
      return;
    }

    if (_audioService.currentState.isRecording) {
      _stopTapRecording();
      return;
    }

    if (_textController.text.trim().isEmpty &&
        _pickedImageFile == null &&
        _pickedFile == null) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final prompt = _textController.text.trim();

    if (_pickedImageFile != null) {
      widget.onSendImage(
        _pickedImageFile!.path,
        _pickedImageBytes,
        prompt,
        l10n,
      );
    } else if (_pickedFile != null) {
      final rawPath = kIsWeb ? null : _pickedFile!.path;
      final safePath = (rawPath != null && rawPath.startsWith('content://'))
          ? null
          : rawPath;
      widget.onSendFile(
        safePath,
        _pickedFileBytes,
        _pickedFile!.name,
        prompt,
        l10n,
      );
    } else {
      widget.onSendText(
        prompt,
        l10n,
      );
    }

    _textController.clear();
    if (mounted) {
      setState(() {
        _pickedImageFile = null;
        _pickedImageBytes = null;
        _pickedFile = null;
        _pickedFileBytes = null;
        _pickedFileSize = null;
      });
    }
    Future.delayed(const Duration(milliseconds: 50), widget.onScrollToBottom);
  }

  Future<void> _startTapRecording() async {
    if (_audioService.currentState.isRecording) {
      await _stopTapRecording();
      return;
    }
    final hasPermission = await _audioService.requestPermission();

    if (!mounted) return;

    if (hasPermission) {
      setState(() {
        _isHoldRecording = false;
        _isCancellingAudio = false;
      });
      await _audioService.startRecording();
    } else {
      _showSnackbar(AppLocalizations.of(context)!.errorMicPermission);
    }
  }

  Future<void> _stopTapRecording() async {
    final recordedDuration = _audioService.currentState.duration;
    final path = await _audioService.stopRecording();
    if (!mounted) return;
    setState(() {
      _isHoldRecording = false;
      _isCancellingAudio = false;
    });
    if (path != null) {
      final l10n = AppLocalizations.of(context)!;
      if (recordedDuration > const Duration(milliseconds: 400)) {
        widget.onSendVoice(path, l10n);
      } else {
        await deleteLocalFile(path);
        _showSnackbar(l10n.recordingTooShort);
      }
    }
  }

  Future<void> _cancelTapRecording() async {
    await _audioService.cancelRecording();
    if (mounted) {
      setState(() {
        _isHoldRecording = false;
        _isCancellingAudio = false;
      });
    }
  }

  Future<void> _handlePickImage() async {
    if (widget.isBotTyping) return;

    try {
      final imageFile =
          await ImagePicker().pickImage(source: ImageSource.gallery);

      if (imageFile != null) {
        final nameOrPath =
            (imageFile.name.isNotEmpty ? imageFile.name : imageFile.path)
                .toLowerCase();
        const allowedImageExts = [
          '.jpg',
          '.jpeg',
          '.png',
          '.webp',
          '.bmp',
          '.gif',
          '.heic',
          '.heif',
        ];
        final hasExt = nameOrPath.contains('.');
        if (hasExt && !allowedImageExts.any(nameOrPath.endsWith)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Выберите изображение (JPG, PNG, WEBP, HEIC). Для документов используйте «Файл / Документ».'),
                backgroundColor: Colors.orange,
              ),
            );
          }
          return;
        }

        final bytes = await imageFile.readAsBytes();
        if (mounted) {
          setState(() {
            _pickedImageFile = imageFile;
            _pickedImageBytes = bytes;
            _pickedFile = null;
            _pickedFileBytes = null;
            _pickedFileSize = null;
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  Future<void> _handlePickFile() async {
    if (widget.isBotTyping) return;

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _allowedFileExtensions,
      );

      if (file == null) return;

      final int? fileSize = await file.length();
      if (fileSize != null && fileSize > _maxFileSizeBytes) {
        _showSnackbar('Файл слишком большой (максимум 20 МБ).');
        return;
      }

      final path = kIsWeb ? null : file.path;
      Uint8List? bytes;
      if (kIsWeb || path == null || path.startsWith('content://')) {
        bytes = await file.readAsBytes();
        if (bytes.length > _maxFileSizeBytes) {
          _showSnackbar('Файл слишком большой (максимум 20 МБ).');
          return;
        }
      }

      final resolvedSize = fileSize ?? bytes?.length;

      if (mounted) {
        setState(() {
          _pickedFile = file;
          _pickedFileBytes = bytes;
          _pickedFileSize = resolvedSize;
          _pickedImageFile = null;
          _pickedImageBytes = null;
        });
      }
    } catch (e) {
      debugPrint('Error picking file: $e');
      _showSnackbar('Ошибка при выборе файла.');
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  IconData _iconForFileName(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.zip')) return Icons.folder_zip_outlined;
    if (lower.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.csv') ||
        lower.endsWith('.xls') ||
        lower.endsWith('.xlsx')) {
      return Icons.table_chart_outlined;
    }
    if (lower.endsWith('.py') ||
        lower.endsWith('.dart') ||
        lower.endsWith('.js') ||
        lower.endsWith('.ts') ||
        lower.endsWith('.json') ||
        lower.endsWith('.html') ||
        lower.endsWith('.css') ||
        lower.endsWith('.sql') ||
        lower.endsWith('.sh')) {
      return Icons.code_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  Future<void> _onLongPressEnd() async {
    final wasHold = _isHoldRecording;
    final wasCancelling = _isCancellingAudio;
    if (mounted) {
      setState(() {
        _isHoldRecording = false;
        _isCancellingAudio = false;
      });
    }
    if (!wasHold || !_audioService.currentState.isRecording) return;

    if (wasCancelling) {
      await _audioService.cancelRecording();
    } else {
      final recordedDuration = _audioService.currentState.duration;
      final path = await _audioService.stopRecording();
      if (!mounted) return;

      final l10n = AppLocalizations.of(context)!;

      if (path != null) {
        if (recordedDuration > const Duration(milliseconds: 500)) {
          widget.onSendVoice(path, l10n);
        } else {
          await deleteLocalFile(path);
          _showSnackbar(l10n.recordingTooShort);
        }
      }
    }
  }

  void _showSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
    ));
  }

  Widget _buildTrailingActionButton(
    AppLocalizations l10n,
    AudioRecordingState audioState,
    bool hasText,
    bool hasAttachment,
    bool isTapRecording,
  ) {
    if (widget.isBotTyping) {
      return StopButton(onPressed: widget.onStopGeneration);
    }

    if (hasText || hasAttachment || isTapRecording) {
      return SendButton(
        onPressed: _handleSendPressed,
        isDisabled: false,
      );
    }

    return RecordButton(
      isRecording: audioState.isRecording,
      isCancelling: _isCancellingAudio,
      onLongPressStart: _isDesktopOrWeb
          ? null
          : (_) async {
              if (_audioService.currentState.isRecording) return;
              setState(() {
                _isHoldRecording = true;
                _isCancellingAudio = false;
              });
              final granted = await _audioService.requestPermission();
              if (!mounted) return;
              if (!granted) {
                setState(() => _isHoldRecording = false);
                _showSnackbar(l10n.errorMicPermission);
                return;
              }
              // If permission dialog interrupted the long press, don't start an orphaned recording.
              if (!_isHoldRecording) return;
              await _audioService.startRecording();
            },
      onLongPressEnd: _isDesktopOrWeb ? null : (_) => _onLongPressEnd(),
      onLongPressCancel: _isDesktopOrWeb
          ? null
          : () {
              if (mounted) {
                setState(() {
                  _isHoldRecording = false;
                  _isCancellingAudio = false;
                });
              }
            },
      onLongPressMoveUpdate: _isDesktopOrWeb
          ? null
          : (details) {
              if (!_isHoldRecording) return;
              final shouldCancel = details.localOffsetFromOrigin.dx < -60;
              if (shouldCancel != _isCancellingAudio) {
                setState(() => _isCancellingAudio = shouldCancel);
              }
            },
      onTap: _startTapRecording,
    );
  }

  Future<void> _toggleAutoExecute(SettingsService settings) async {
    if (settings.autoExecuteActions) {
      await settings.setAutoExecuteActions(false);
      return;
    }
    if (settings.hasSeenAutoExecuteWarning) {
      await settings.setAutoExecuteActions(true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AlertDialog(
          icon: Icon(
            Icons.warning_amber_rounded,
            color: Colors.amber.shade700,
            size: 34,
          ),
          title: const Text('Режим автовыполнения'),
          content: const Text(
            'Пикселька будет запускать действия на устройстве сразу, без кнопки подтверждения.\n\n'
            'Потенциально опасные команды всё равно потребуют ручного подтверждения. '
            'Отключить режим можно в любой момент одним нажатием на «Авто».',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: const Text('Включить'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await settings.markAutoExecuteWarningSeen();
      await settings.setAutoExecuteActions(true);
    }
  }

  Widget _buildModeChip({
    required ThemeData theme,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isActive
        ? (isDark
            ? const Color(0xFF1F1836)
            : theme.colorScheme.primary.withAlpha(22))
        : Colors.transparent;
    final borderColor = isActive
        ? theme.colorScheme.primary.withAlpha(isDark ? 190 : 170)
        : theme.dividerColor.withAlpha(isDark ? 170 : 190);
    final textColor = isActive
        ? (isDark ? const Color(0xFFD9C6FF) : theme.colorScheme.primary)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bgColor,
      shape: StadiumBorder(
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              color: textColor,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settings = context.watch<SettingsService>();
    final audioState = _audioService.currentState;
    final hasText = _textController.text.trim().isNotEmpty;
    final hasImage = _pickedImageFile != null;
    final hasFile = _pickedFile != null;
    final isTapRecording = audioState.isRecording && !_isHoldRecording;

    final bool enterSendsMessage = _isDesktopOrWeb && !widget.isBotTyping;

    final isDark = theme.brightness == Brightness.dark;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    Widget textField = TextField(
      controller: _textController,
      maxLines: 5,
      minLines: 1,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      textInputAction: _isDesktopOrWeb ? null : TextInputAction.newline,
      decoration: InputDecoration(
        hintText: isEnglish ? 'Write a message...' : 'Написать...',
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      ),
    );

    if (_isDesktopOrWeb) {
      textField = CallbackShortcuts(
        bindings: {
          if (enterSendsMessage)
            const SingleActivator(LogicalKeyboardKey.enter): _handleSendPressed,
          const SingleActivator(LogicalKeyboardKey.keyV, control: true):
              _handlePaste,
          const SingleActivator(LogicalKeyboardKey.keyV, meta: true):
              _handlePaste,
        },
        child: textField,
      );
    }

    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasImage && _pickedImageBytes != null) _buildImagePreview(),
              if (hasFile) _buildFilePreview(theme),
              Container(
                padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF111114)
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: audioState.isRecording
                        ? theme.colorScheme.error.withAlpha(160)
                        : theme.dividerColor.withAlpha(isDark ? 185 : 200),
                    width: 1.0,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (isTapRecording)
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red, size: 22),
                        onPressed: _cancelTapRecording,
                        tooltip: l10n.cancel,
                        visualDensity: VisualDensity.compact,
                      )
                    else if (!audioState.isRecording)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 1),
                        child: AttachmentButton(
                          isDisabled: widget.isBotTyping,
                          onPickImage: _handlePickImage,
                          onPickFile: _handlePickFile,
                        ),
                      ),
                    Expanded(
                      child: audioState.isRecording
                          ? Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              child: RecordingIndicator(
                                isCancelling: _isCancellingAudio,
                                recordDuration: audioState.duration,
                                showSwipeText: _isHoldRecording,
                              ),
                            )
                          : textField,
                    ),
                    if (!audioState.isRecording) ...[
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: _buildModeChip(
                          theme: theme,
                          label: isEnglish ? 'Auto' : 'Авто',
                          isActive: settings.autoExecuteActions,
                          onTap: () => _toggleAutoExecute(settings),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    _buildTrailingActionButton(
                      l10n,
                      audioState,
                      hasText,
                      hasImage || hasFile,
                      isTapRecording,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 50, right: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                _pickedImageBytes!,
                height: 80,
                width: 80,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                      height: 80,
                      width: 80,
                      color: Colors.grey,
                      child: const Icon(Icons.broken_image));
                },
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => setState(() {
                  _pickedImageFile = null;
                  _pickedImageBytes = null;
                }),
                child: const CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close, color: Colors.white, size: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilePreview(ThemeData theme) {
    final file = _pickedFile!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 50, right: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withAlpha(120),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _iconForFileName(file.name),
                size: 22,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (_pickedFileSize != null && _pickedFileSize! > 0)
                      Text(
                        _formatFileSize(_pickedFileSize!),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => setState(() {
                  _pickedFile = null;
                  _pickedFileBytes = null;
                  _pickedFileSize = null;
                }),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}