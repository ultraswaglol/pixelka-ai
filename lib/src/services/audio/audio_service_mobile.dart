import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

@immutable
class AudioRecordingState {
  final bool isRecording;
  final Duration duration;

  const AudioRecordingState({
    this.isRecording = false,
    this.duration = Duration.zero,
  });
}

class AudioRecordingService {
  final AudioRecorder _audioRecorder = AudioRecorder();
  StreamSubscription<int>? _timerSubscription;
  DateTime? _startTime;
  String? _recordingPath;

  final ValueNotifier<AudioRecordingState> stateNotifier =
      ValueNotifier(const AudioRecordingState());

  AudioRecordingState get currentState => stateNotifier.value;

  AudioRecordingService();

  Future<bool> requestPermission() async {
    try {
      return await _audioRecorder.hasPermission();
    } catch (e) {
      debugPrint("Error checking microphone permission: $e");
      return false;
    }
  }

  Future<void> startRecording() async {
    try {
      if (!await _audioRecorder.hasPermission()) return;

      final dir = await getTemporaryDirectory();
      final isLinux = Platform.isLinux;
      final ext = isLinux ? 'wav' : 'm4a';
      final encoder = isLinux ? AudioEncoder.wav : AudioEncoder.aacLc;

      _recordingPath =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.$ext';

      await _audioRecorder.start(
        RecordConfig(encoder: encoder),
        path: _recordingPath!,
      );

      _startTime = DateTime.now();
      _startTimer();
      stateNotifier.value = const AudioRecordingState(isRecording: true);
    } catch (e) {
      debugPrint("Error starting recording: $e");
      _resetState();
    }
  }

  Future<String?> stopRecording() async {
    _stopTimer();
    String? path;
    try {
      if (await _audioRecorder.isRecording()) {
        path = await _audioRecorder.stop();
      }
    } catch (e) {
      debugPrint("Error stopping recording: $e");
    }

    final resultPath = path ?? _recordingPath;
    _resetState();

    if (resultPath != null && await File(resultPath).exists()) {
      return resultPath;
    }
    return null;
  }

  Future<void> cancelRecording() async {
    _stopTimer();
    try {
      if (await _audioRecorder.isRecording()) {
        await _audioRecorder.cancel();
      }
      if (_recordingPath != null) {
        final file = File(_recordingPath!);
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (e) {
      debugPrint("Error cancelling recording: $e");
    }
    _resetState();
  }

  void _startTimer() {
    _timerSubscription?.cancel();
    _timerSubscription =
        Stream.periodic(const Duration(milliseconds: 100), (x) => x)
            .listen((_) {
      if (_startTime != null) {
        final duration = DateTime.now().difference(_startTime!);
        stateNotifier.value = AudioRecordingState(
          isRecording: true,
          duration: duration,
        );
      }
    });
  }

  void _stopTimer() {
    _timerSubscription?.cancel();
    _timerSubscription = null;
    _startTime = null;
  }

  void _resetState() {
    _recordingPath = null;
    stateNotifier.value = const AudioRecordingState();
  }

  void dispose() {
    _stopTimer();
    _audioRecorder.dispose();
    stateNotifier.dispose();
  }
}