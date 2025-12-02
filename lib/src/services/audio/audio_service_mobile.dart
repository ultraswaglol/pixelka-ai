import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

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
  FlutterSoundRecorder? _audioRecorder;
  StreamSubscription? _recorderSubscription;
  String? _recordingPath;

  final ValueNotifier<AudioRecordingState> stateNotifier =
      ValueNotifier(const AudioRecordingState());

  AudioRecordingState get currentState => stateNotifier.value;

  AudioRecordingService();

  Future<void> _ensureRecorderInitialized() async {
    if (_audioRecorder != null) return;
    try {
      _audioRecorder = FlutterSoundRecorder();
      await _audioRecorder!.openRecorder();
      await _audioRecorder!
          .setSubscriptionDuration(const Duration(milliseconds: 100));
    } catch (e) {
      debugPrint("Error initializing recorder: $e");
      _audioRecorder = null;
    }
  }

  Future<bool> requestPermission() async {
    var status = await Permission.microphone.status;
    if (!status.isGranted) {
      status = await Permission.microphone.request();
    }
    return status.isGranted;
  }

  Future<void> startRecording() async {
    await _ensureRecorderInitialized();
    if (_audioRecorder == null) return;

    try {
      final dir = await getTemporaryDirectory();
      _recordingPath =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.aac';
      await _audioRecorder!
          .startRecorder(toFile: _recordingPath, codec: Codec.aacADTS);

      _recorderSubscription?.cancel();
      _recorderSubscription = _audioRecorder!.onProgress!.listen((event) {
        stateNotifier.value = AudioRecordingState(
          isRecording: true,
          duration: event.duration,
        );
      });
      stateNotifier.value = const AudioRecordingState(isRecording: true);
    } catch (e) {
      debugPrint("Error starting recording: $e");
    }
  }

  Future<String?> stopRecording() async {
    if (_audioRecorder == null || !_audioRecorder!.isRecording) return null;

    try {
      await _audioRecorder!.stopRecorder();
    } catch (e) {
      debugPrint("Error stopping: $e");
    }

    final path = _recordingPath;
    _resetState();

    if (path != null && await File(path).exists()) {
      return path;
    }
    return null;
  }

  Future<void> cancelRecording() async {
    if (_audioRecorder == null || !_audioRecorder!.isRecording) return;
    try {
      await _audioRecorder!.stopRecorder();
      if (_recordingPath != null) {
        final file = File(_recordingPath!);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {}
    _resetState();
  }

  void _resetState() {
    _recorderSubscription?.cancel();
    _recorderSubscription = null;
    _recordingPath = null;
    stateNotifier.value = const AudioRecordingState();
  }

  void dispose() {
    _recorderSubscription?.cancel();
    _audioRecorder?.closeRecorder();
    stateNotifier.dispose();
  }
}
