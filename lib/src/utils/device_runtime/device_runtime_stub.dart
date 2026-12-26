class RuntimeExecResult {
  final bool ok;
  final String message;
  final String? output;

  const RuntimeExecResult({
    required this.ok,
    required this.message,
    this.output,
  });
}

Future<RuntimeExecResult> runLocalCommand(String command) async {
  return const RuntimeExecResult(
    ok: false,
    message: 'Локальный терминал недоступен в браузере',
  );
}

Future<RuntimeExecResult> checkLocalNetwork(String host, {int port = 443}) async {
  return const RuntimeExecResult(
    ok: false,
    message: 'Проверка TCP-сети недоступна в браузере',
  );
}

Future<RuntimeExecResult> getDesktopDeviceStatus() async {
  return const RuntimeExecResult(
    ok: false,
    message: 'Статус устройства недоступен в браузере',
  );
}