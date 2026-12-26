import 'package:ai_chat/src/models/chat_message.dart';
import 'package:ai_chat/src/utils/desktop_audio/desktop_audio.dart';
import 'package:ai_chat/src/widgets/message_contents/text_content.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

class AudioContent extends StatefulWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const AudioContent({
    super.key,
    required this.message,
    required this.onBubbleColor,
  });

  @override
  State<AudioContent> createState() => _AudioContentState();
}

class _AudioContentState extends State<AudioContent> {
  AudioPlayer? _audioPlayer;
  DesktopAudioPlayer? _desktopPlayer;
  bool _isPlayerInitialized = false;
  bool _isDesktopPlaying = false;
  String? _errorText;
  bool _showTranscript = false;

  bool get _isLinuxDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  @override
  void initState() {
    super.initState();
    if (widget.message.audioPath != null &&
        widget.message.audioPath!.isNotEmpty) {
      if (_isLinuxDesktop) {
        _desktopPlayer = DesktopAudioPlayer();
        _isPlayerInitialized = true;
      } else {
        _initMobilePlayer();
      }
    }
  }

  @override
  void didUpdateWidget(covariant AudioContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.audioPath != widget.message.audioPath) {
      _errorText = null;
      if (_isLinuxDesktop) {
        _desktopPlayer?.stop();
        _isDesktopPlaying = false;
      } else {
        _audioPlayer?.dispose();
        _audioPlayer = null;
        _isPlayerInitialized = false;
        if (widget.message.audioPath != null &&
            widget.message.audioPath!.isNotEmpty) {
          _initMobilePlayer();
        }
      }
    }
  }

  @override
  void dispose() {
    _audioPlayer?.dispose();
    _audioPlayer = null;
    _desktopPlayer?.dispose();
    _desktopPlayer = null;
    super.dispose();
  }

  Future<void> _initMobilePlayer() async {
    _audioPlayer = AudioPlayer();
    try {
      if (!mounted || _audioPlayer == null) return;

      final path = widget.message.audioPath!;
      final uri = kIsWeb ? Uri.parse(path) : Uri.file(path);
      await _audioPlayer!.setAudioSource(AudioSource.uri(uri));

      if (mounted) {
        setState(() {
          _isPlayerInitialized = true;
        });
      }
    } catch (e) {
      debugPrint('Error initializing audio player: $e');
      if (mounted) {
        setState(() {
          _errorText = 'Не удалось открыть аудио';
        });
      }
    }
  }

  Future<void> _toggleLinuxPlayback() async {
    final player = _desktopPlayer;
    final path = widget.message.audioPath;
    if (player == null || path == null) return;

    if (_isDesktopPlaying) {
      await player.stop();
      if (mounted) setState(() => _isDesktopPlaying = false);
      return;
    }

    final started = await player.play(
      path,
      onComplete: () {
        if (mounted) setState(() => _isDesktopPlaying = false);
      },
    );

    if (!mounted) return;
    if (started) {
      setState(() {
        _isDesktopPlaying = true;
        _errorText = null;
      });
    } else {
      setState(() {
        _errorText = 'Установите mpv или ffmpeg для звука на Linux';
      });
    }
  }

  String _formatDuration(Duration? d) {
    if (d == null) return '00:00';
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _buildTranscriptToggle() {
    if (widget.message.text.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: _showTranscript ? 'Скрыть текст' : 'Показать текст',
      icon: Icon(
        _showTranscript ? Icons.expand_less_rounded : Icons.subject_rounded,
        size: 20,
        color: widget.onBubbleColor.withAlpha(190),
      ),
      onPressed: () => setState(() => _showTranscript = !_showTranscript),
    );
  }

  Widget _buildLinuxPlayer() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(
            _isDesktopPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
            color: widget.onBubbleColor,
          ),
          onPressed: _toggleLinuxPlayback,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            _errorText ??
                (_isDesktopPlaying ? 'Воспроизведение...' : 'Голосовой ответ'),
            style: TextStyle(
              color: _errorText != null
                  ? Theme.of(context).colorScheme.error
                  : widget.onBubbleColor,
              fontSize: 14,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 4),
        _buildTranscriptToggle(),
      ],
    );
  }

  Widget _buildMobilePlayer() {
    if (_audioPlayer == null) {
      return const SizedBox.shrink();
    }
    if (_errorText != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.volume_off_rounded,
              size: 20, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              _errorText!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          _buildTranscriptToggle(),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_isPlayerInitialized)
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: widget.onBubbleColor.withAlpha(178),
                ),
              )
            else
              StreamBuilder<PlayerState>(
                stream: _audioPlayer!.playerStateStream,
                builder: (context, snapshot) {
                  final playerState = snapshot.data;
                  final processingState = playerState?.processingState;
                  final playing = playerState?.playing;
                  if (processingState == ProcessingState.loading ||
                      processingState == ProcessingState.buffering) {
                    return const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    );
                  } else if (playing != true) {
                    return IconButton(
                      icon: Icon(Icons.play_arrow, color: widget.onBubbleColor),
                      onPressed: _audioPlayer!.play,
                    );
                  } else if (processingState != ProcessingState.completed) {
                    return IconButton(
                      icon: Icon(Icons.pause, color: widget.onBubbleColor),
                      onPressed: _audioPlayer!.pause,
                    );
                  } else {
                    return IconButton(
                      icon: Icon(Icons.replay, color: widget.onBubbleColor),
                      onPressed: () {
                        _audioPlayer!.seek(Duration.zero);
                        _audioPlayer!.play();
                      },
                    );
                  }
                },
              ),
            Expanded(
              child: StreamBuilder<Duration?>(
                stream: _audioPlayer!.durationStream,
                builder: (context, durationSnapshot) {
                  final duration = durationSnapshot.data ?? Duration.zero;
                  return StreamBuilder<Duration>(
                    stream: _audioPlayer!.positionStream,
                    builder: (context, positionSnapshot) {
                      var position = positionSnapshot.data ?? Duration.zero;
                      if (position > duration) {
                        position = duration;
                      }
                      final maxValue = duration.inMilliseconds.toDouble();
                      return Slider(
                        value: position.inMilliseconds
                            .toDouble()
                            .clamp(0.0, maxValue > 0 ? maxValue : 1.0),
                        max: maxValue > 0 ? maxValue : 1.0,
                        min: 0.0,
                        onChanged: maxValue > 0
                            ? (value) {
                                _audioPlayer!
                                    .seek(Duration(milliseconds: value.toInt()));
                              }
                            : null,
                        activeColor: widget.onBubbleColor,
                        inactiveColor: widget.onBubbleColor.withAlpha(97),
                      );
                    },
                  );
                },
              ),
            ),
            _buildTranscriptToggle(),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              StreamBuilder<Duration>(
                stream: _audioPlayer!.positionStream,
                builder: (context, snapshot) {
                  return Text(
                    _formatDuration(snapshot.data ?? Duration.zero),
                    style: TextStyle(
                      color: widget.onBubbleColor.withAlpha(178),
                      fontSize: 12,
                    ),
                  );
                },
              ),
              StreamBuilder<Duration?>(
                stream: _audioPlayer!.durationStream,
                builder: (context, snapshot) {
                  return Text(
                    _formatDuration(snapshot.data),
                    style: TextStyle(
                      color: widget.onBubbleColor.withAlpha(178),
                      fontSize: 12,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _isLinuxDesktop ? _buildLinuxPlayer() : _buildMobilePlayer(),
          if (_showTranscript && widget.message.text.trim().isNotEmpty) ...[
            const Divider(height: 12),
            TextContent(
              message: widget.message,
              onBubbleColor: widget.onBubbleColor,
            ),
          ],
        ],
      ),
    );
  }
}