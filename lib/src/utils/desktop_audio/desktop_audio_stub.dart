class DesktopAudioPlayer {
  bool get isPlaying => false;

  Future<bool> play(String path, {void Function()? onComplete}) async => false;

  Future<void> stop() async {}

  void dispose() {}
}