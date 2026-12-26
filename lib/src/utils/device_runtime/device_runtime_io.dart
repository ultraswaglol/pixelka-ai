import 'dart:async';
import 'dart:convert';
import 'dart:io';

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

Future<RuntimeExecResult> runLocalCommand(
  String command, {
  Duration timeout = const Duration(seconds: 15),
}) async {
  if (!(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
    return const RuntimeExecResult(
      ok: false,
      message: 'Локальный терминал доступен только на компьютере',
    );
  }

  final trimmed = command.trim();
  if (trimmed.isEmpty) {
    return const RuntimeExecResult(ok: false, message: 'Пустая команда');
  }

  Process? process;
  try {
    final exe = Platform.isWindows ? 'cmd' : 'bash';
    final args = Platform.isWindows ? ['/c', trimmed] : ['-c', trimmed];
    process = await Process.start(exe, args);

    final stdoutFuture =
        process.stdout.transform(const Utf8Decoder(allowMalformed: true)).join();
    final stderrFuture =
        process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();

    final exitCode = await process.exitCode.timeout(timeout);
    final stdoutStr = (await stdoutFuture).trimRight();
    final stderrStr = (await stderrFuture).trimRight();

    final combined = StringBuffer();
    if (stdoutStr.isNotEmpty) combined.write(stdoutStr);
    if (stderrStr.isNotEmpty) {
      if (combined.isNotEmpty) combined.write('\n--- stderr ---\n');
      combined.write(stderrStr);
    }

    var out = combined.toString();
    if (out.length > 6000) {
      out = '${out.substring(0, 6000)}\n... [вывод обрезан]';
    }

    return RuntimeExecResult(
      ok: exitCode == 0,
      message: exitCode == 0
          ? 'Команда выполнена (код 0)'
          : 'Завершено с кодом $exitCode',
      output: out.isEmpty ? '(пустой вывод)' : out,
    );
  } on TimeoutException {
    try {
      process?.kill(ProcessSignal.sigkill);
    } catch (_) {}
    return RuntimeExecResult(
      ok: false,
      message: 'Превышен таймаут (${timeout.inSeconds} с)',
    );
  } catch (e) {
    return RuntimeExecResult(
      ok: false,
      message: 'Ошибка запуска: $e',
    );
  }
}

Future<RuntimeExecResult> checkLocalNetwork(
  String rawHost, {
  int port = 443,
}) async {
  var host = rawHost.trim();
  if (host.startsWith('http://') || host.startsWith('https://')) {
    host = Uri.tryParse(host)?.host ?? host;
  }
  host = host.split('/').first.trim();

  if (host.isEmpty) {
    return const RuntimeExecResult(ok: false, message: 'Не указан хост');
  }

  final lines = <String>['Хост: $host'];
  final dnsSw = Stopwatch()..start();

  List<InternetAddress> addresses;
  try {
    addresses = await InternetAddress.lookup(host)
        .timeout(const Duration(seconds: 4));
    dnsSw.stop();
    if (addresses.isEmpty) {
      return RuntimeExecResult(
        ok: false,
        message: 'DNS не вернул адресов для $host',
        output: lines.join('\n'),
      );
    }
    final ips = addresses.take(4).map((a) => a.address).join(', ');
    lines.add('IP: $ips (DNS: ${dnsSw.elapsedMilliseconds} мс)');
  } catch (e) {
    dnsSw.stop();
    lines.add('DNS ошибка: $e');
    return RuntimeExecResult(
      ok: false,
      message: 'Не удалось разрешить DNS для $host',
      output: lines.join('\n'),
    );
  }

  final tcpSw = Stopwatch()..start();
  try {
    final socket = await Socket.connect(
      addresses.first,
      port,
      timeout: const Duration(seconds: 4),
    );
    tcpSw.stop();
    socket.destroy();
    lines.add('TCP :$port — доступен (${tcpSw.elapsedMilliseconds} мс)');
    return RuntimeExecResult(
      ok: true,
      message: '$host:$port доступен (${tcpSw.elapsedMilliseconds} мс)',
      output: lines.join('\n'),
    );
  } catch (e) {
    tcpSw.stop();
    lines.add('TCP :$port — недоступен ($e)');
    return RuntimeExecResult(
      ok: false,
      message: 'Порт $port на $host недоступен',
      output: lines.join('\n'),
    );
  }
}

Future<RuntimeExecResult> getDesktopDeviceStatus() async {
  final lines = <String>[
    'ОС: ${Platform.operatingSystem} (${Platform.operatingSystemVersion})',
  ];

  // Локальные IPv4-адреса
  try {
    final interfaces = await NetworkInterface.list(
      includeLoopback: false,
      type: InternetAddressType.IPv4,
    );
    final ips = <String>[];
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        ips.add('${iface.name}: ${addr.address}');
      }
    }
    lines.add('Сеть: ${ips.isEmpty ? "нет активных интерфейсов" : ips.join(", ")}');
  } catch (_) {}

  if (Platform.isLinux) {
    // Батарея (если ноутбук)
    for (final bat in ['BAT0', 'BAT1']) {
      final capFile = File('/sys/class/power_supply/$bat/capacity');
      if (await capFile.exists()) {
        final cap = (await capFile.readAsString()).trim();
        final statusFile = File('/sys/class/power_supply/$bat/status');
        final st = await statusFile.exists()
            ? (await statusFile.readAsString()).trim()
            : '';
        lines.add('Батарея: $cap%${st.isNotEmpty ? " ($st)" : ""}');
        break;
      }
    }

    // ОЗУ
    try {
      final memRes = await Process.run('free', ['-h']);
      if (memRes.exitCode == 0) {
        final memLines = memRes.stdout.toString().trim().split('\n');
        if (memLines.length >= 2) {
          final cols = memLines[1].split(RegExp(r'\s+'));
          if (cols.length >= 7) {
            lines.add('ОЗУ: всего ${cols[1]}, занято ${cols[2]}, доступно ${cols[6]}');
          }
        }
      }
    } catch (_) {}

    // Диск /
    try {
      final dfRes = await Process.run('df', ['-h', '/']);
      if (dfRes.exitCode == 0) {
        final dfLines = dfRes.stdout.toString().trim().split('\n');
        if (dfLines.length >= 2) {
          final cols = dfLines[1].split(RegExp(r'\s+'));
          if (cols.length >= 5) {
            lines.add('Диск /: всего ${cols[1]}, свободно ${cols[3]} (${cols[4]} занято)');
          }
        }
      }
    } catch (_) {}
  }

  return RuntimeExecResult(
    ok: true,
    message: 'Статус устройства получен',
    output: lines.join('\n'),
  );
}