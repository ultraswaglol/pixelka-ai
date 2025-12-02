import 'dart:async';
import 'package:flutter/foundation.dart';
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
  StreamSubscription? _timerSubscription;
  DateTime? _startTime;

  final ValueNotifier<AudioRecordingState> stateNotifier =
      ValueNotifier(const AudioRecordingState());

  AudioRecordingState get currentState => stateNotifier.value;

  AudioRecordingService() {
    debugPrint("🎤 AudioRecordingService: Web implementation initialized");
  }

  Future<bool> requestPermission() async {
    return await _audioRecorder.hasPermission();
  }

  Future<void> startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        await _audioRecorder.start(const RecordConfig(), path: '');

        _startTime = DateTime.now();
        _startTimer();

        stateNotifier.value = const AudioRecordingState(isRecording: true);
        debugPrint("🎤 Recording started (Web)");
      }
    } catch (e) {
      debugPrint("Error starting recording web: $e");
    }
  }

  Future<String?> stopRecording() async {
    _stopTimer();
    try {
      final path = await _audioRecorder.stop();
      debugPrint("🎤 Recording stopped. Blob URL: $path");

      _resetState();
      return path;
    } catch (e) {
      debugPrint("Error stopping recording web: $e");
      _resetState();
      return null;
    }
  }

  Future<void> cancelRecording() async {
    _stopTimer();
    try {
      await _audioRecorder.stop();
    } catch (_) {}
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
    stateNotifier.value = const AudioRecordingState();
  }

  void dispose() {
    _stopTimer();
    _audioRecorder.dispose();
    stateNotifier.dispose();
  }
}
