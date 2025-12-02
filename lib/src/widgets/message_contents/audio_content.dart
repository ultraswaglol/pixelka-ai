import 'package:ai_chat/src/models/chat_message.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

class AudioContent extends StatefulWidget {
  final ChatMessage message;
  final Color onBubbleColor;

  const AudioContent(
      {super.key, required this.message, required this.onBubbleColor});

  @override
  State<AudioContent> createState() => _AudioContentState();
}

class _AudioContentState extends State<AudioContent> {
  AudioPlayer? _audioPlayer;
  bool _isPlayerInitialized = false;

  @override
  void initState() {
    super.initState();
    if (widget.message.audioPath != null &&
        widget.message.audioPath!.isNotEmpty) {
      _initPlayer();
    }
  }

  @override
  void dispose() {
    _audioPlayer?.dispose();
    _audioPlayer = null;
    super.dispose();
  }

  Future<void> _initPlayer() async {
    _audioPlayer = AudioPlayer();
    try {
      if (!mounted || _audioPlayer == null) return;

      if (kIsWeb) {
        await _audioPlayer!.setAudioSource(
            AudioSource.uri(Uri.parse(widget.message.audioPath!)));
      } else {
        await _audioPlayer!.setAudioSource(
            AudioSource.uri(Uri.parse("file://${widget.message.audioPath!}")));
      }

      if (mounted) {
        setState(() {
          _isPlayerInitialized = true;
        });
      }
    } catch (e) {
      debugPrint("Error initializing audio player: $e");
    }
  }

  String _formatDuration(Duration? d) {
    if (d == null) return "00:00";
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return "$minutes:$seconds";
  }

  @override
  Widget build(BuildContext context) {
    if (_audioPlayer == null) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_isPlayerInitialized)
                SizedBox(
                  width: 32,
                  height: 32,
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
                        width: 32,
                        height: 32,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      );
                    } else if (playing != true) {
                      return IconButton(
                        icon:
                            Icon(Icons.play_arrow, color: widget.onBubbleColor),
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
                        onPressed: () => _audioPlayer!.seek(Duration.zero),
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
                              .clamp(0.0, maxValue),
                          max: maxValue > 0 ? maxValue : 1.0,
                          min: 0.0,
                          onChanged: (value) {
                            _audioPlayer!
                                .seek(Duration(milliseconds: value.toInt()));
                          },
                          activeColor: widget.onBubbleColor,
                          inactiveColor: widget.onBubbleColor.withAlpha(97),
                        );
                      },
                    );
                  },
                ),
              ),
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
                          fontSize: 12),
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
                          fontSize: 12),
                    );
                  },
                ),
              ],
            ),
          )
        ],
      ),
    );
  }
}
