import 'dart:io';
import 'package:flutter/foundation.dart';

class DesktopAudioPlayer {
  Process? _process;
  bool _isPlaying = false;

  bool get isPlaying => _isPlaying;

  Future<bool> play(String path, {void Function()? onComplete}) async {
    await stop();

    if (!await File(path).exists()) {
      debugPrint('DesktopAudioPlayer: file not found: $path');
      return false;
    }

    final candidates = <List<String>>[
      ['mpv', '--no-video', '--really-quiet', path],
      ['ffplay', '-nodisp', '-autoexit', '-loglevel', 'quiet', path],
      ['gst-play-1.0', '--quiet', path],
      ['mpg123', '-q', path],
      ['cvlc', '--play-and-exit', '--quiet', path],
    ];

    for (final cmd in candidates) {
      try {
        final process = await Process.start(cmd.first, cmd.sublist(1));
        _process = process;
        _isPlaying = true;

        process.exitCode.then((_) {
          if (_process == process) {
            _process = null;
            _isPlaying = false;
            onComplete?.call();
          }
        });
        return true;
      } on ProcessException {
        continue;
      } catch (e) {
        debugPrint('DesktopAudioPlayer error with ${cmd.first}: $e');
      }
    }

    return false;
  }

  Future<void> stop() async {
    final proc = _process;
    _process = null;
    _isPlaying = false;
    if (proc != null) {
      try {
        proc.kill();
      } catch (_) {}
    }
  }

  void dispose() {
    stop();
  }
}