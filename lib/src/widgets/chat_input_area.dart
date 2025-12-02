import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/services/audio_recording_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'chat_input/action_buttons.dart';
import 'chat_input/recording_indicator.dart';

class ChatInputArea extends StatefulWidget {
  final bool isBotTyping;

  final Function(String, AppLocalizations) onSendText;
  final Function(String, Uint8List?, String?, AppLocalizations) onSendImage;
  final Function(String, AppLocalizations) onSendVoice;

  final VoidCallback onScrollToBottom;

  const ChatInputArea({
    super.key,
    required this.isBotTyping,
    required this.onSendText,
    required this.onSendImage,
    required this.onSendVoice,
    required this.onScrollToBottom,
  });

  @override
  State<ChatInputArea> createState() => _ChatInputAreaState();
}

class _ChatInputAreaState extends State<ChatInputArea> {
  final TextEditingController _textController = TextEditingController();
  final AudioRecordingService _audioService = AudioRecordingService();

  XFile? _pickedImageFile;
  Uint8List? _pickedImageBytes;
  bool _isCancellingAudio = false;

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

  void _handleSendPressed() {
    if (widget.isBotTyping) {
      return;
    }

    if (kIsWeb && _audioService.currentState.isRecording) {
      _stopWebRecording();
      return;
    }

    if (_textController.text.trim().isEmpty && _pickedImageFile == null) {
      return;
    }

    final l10n = AppLocalizations.of(context)!;

    if (_pickedImageFile != null) {
      widget.onSendImage(
        _pickedImageFile!.path,
        _pickedImageBytes,
        _textController.text.trim(),
        l10n,
      );
    } else {
      widget.onSendText(
        _textController.text.trim(),
        l10n,
      );
    }

    _textController.clear();
    if (mounted) {
      setState(() {
        _pickedImageFile = null;
        _pickedImageBytes = null;
      });
    }
    Future.delayed(const Duration(milliseconds: 50), widget.onScrollToBottom);
  }

  Future<void> _startWebRecording() async {
    final hasPermission = await _audioService.requestPermission();

    if (!mounted) return;

    if (hasPermission) {
      _audioService.startRecording();
    } else {
      _showSnackbar(AppLocalizations.of(context)!.errorMicPermission);
    }
  }

  Future<void> _stopWebRecording() async {
    final path = await _audioService.stopRecording();
    if (!mounted) return;
    if (path != null) {
      final l10n = AppLocalizations.of(context)!;
      widget.onSendVoice(path, l10n);
    }
  }

  Future<void> _cancelWebRecording() async {
    await _audioService.cancelRecording();
  }

  Future<void> _handlePickImage() async {
    if (widget.isBotTyping) return;

    try {
      final imageFile =
          await ImagePicker().pickImage(source: ImageSource.gallery);

      if (imageFile != null) {
        final path = imageFile.path.toLowerCase();

        if (!path.endsWith('.jpg') &&
            !path.endsWith('.jpeg') &&
            !path.endsWith('.png') &&
            !path.endsWith('.webp') &&
            !path.endsWith('.bmp')) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Пожалуйста, выберите изображение (JPG, PNG). Файлы пока не поддерживаются.'),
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
          });
        }
      }
    } catch (e) {
      debugPrint("Error picking image: $e");
    }
  }

  Future<void> _onLongPressEnd() async {
    if (_isCancellingAudio) {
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
          _showSnackbar(l10n.recordingTooShort);
        }
      }
    }
    if (mounted) setState(() => _isCancellingAudio = false);
  }

  void _showSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final audioState = _audioService.currentState;
    final hasText = _textController.text.trim().isNotEmpty;
    final hasImage = _pickedImageFile != null;
    final isWebRecording = kIsWeb && audioState.isRecording;

    final bool enterSendsMessage = kIsWeb && !widget.isBotTyping;

    Widget textField = TextField(
      controller: _textController,
      maxLines: 5,
      minLines: 1,
      textCapitalization: TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      textInputAction: kIsWeb ? null : TextInputAction.newline,
      decoration: InputDecoration(
        hintText: l10n.askMeAnything,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );

    if (enterSendsMessage) {
      textField = CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter): _handleSendPressed,
        },
        child: textField,
      );
    }

    return Material(
      color: theme.scaffoldBackgroundColor,
      elevation: 1,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasImage && _pickedImageBytes != null) _buildImagePreview(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (isWebRecording)
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red, size: 28),
                      onPressed: _cancelWebRecording,
                      tooltip: l10n.cancel,
                    )
                  else if (!audioState.isRecording)
                    AttachmentButton(
                      onPressed: widget.isBotTyping ? () {} : _handlePickImage,
                    ),
                  Expanded(
                    child: audioState.isRecording
                        ? RecordingIndicator(
                            isCancelling: _isCancellingAudio,
                            recordDuration: audioState.duration,
                            showSwipeText: !kIsWeb,
                          )
                        : textField,
                  ),
                  const SizedBox(width: 8.0),
                  hasText || hasImage || isWebRecording
                      ? SendButton(
                          onPressed: _handleSendPressed,
                          isDisabled: widget.isBotTyping,
                        )
                      : RecordButton(
                          isRecording: audioState.isRecording,
                          isCancelling: _isCancellingAudio,
                          onLongPressStart: (widget.isBotTyping || kIsWeb)
                              ? null
                              : (_) async {
                                  final granted =
                                      await _audioService.requestPermission();
                                  if (!mounted) return;
                                  if (granted) {
                                    _audioService.startRecording();
                                  } else {
                                    _showSnackbar(l10n.errorMicPermission);
                                  }
                                },
                          onLongPressEnd:
                              kIsWeb ? null : (_) => _onLongPressEnd(),
                          onLongPressMoveUpdate: kIsWeb
                              ? null
                              : (details) {
                                  final shouldCancel =
                                      details.localOffsetFromOrigin.dx < -60;
                                  if (shouldCancel != _isCancellingAudio) {
                                    setState(() =>
                                        _isCancellingAudio = shouldCancel);
                                  }
                                },
                          onTap: (widget.isBotTyping && !isWebRecording)
                              ? null
                              : (kIsWeb ? _startWebRecording : null),
                        ),
                ],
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
}
