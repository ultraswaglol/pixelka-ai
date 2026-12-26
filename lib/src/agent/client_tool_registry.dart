import 'package:ai_chat/src/models/agent_event.dart';
import 'package:ai_chat/src/utils/dart_tools/dart_tools.dart';
import 'package:ai_chat/src/utils/device_runtime/device_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

class ClientActionResult {
  final bool ok;
  final String message;
  final String? output;
  final String? resultPath;
  final String? resultType; // 'image' | 'file'

  const ClientActionResult({
    required this.ok,
    required this.message,
    this.output,
    this.resultPath,
    this.resultType,
  });
}

class ClientToolRegistry {
  ClientToolRegistry._();

  static const MethodChannel _channel = MethodChannel('pixelka/device_actions');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<ClientActionResult> saveLocalFileToDownloads(
    String path, {
    String? fileName,
  }) async {
    if (!_isAndroid) {
      return const ClientActionResult(
        ok: false,
        message: 'Сохранение в Загрузки через MediaStore доступно на Android',
      );
    }
    try {
      final raw = await _channel.invokeMethod<dynamic>('save_local_file', {
        'path': path,
        if (fileName != null && fileName.isNotEmpty) 'fileName': fileName,
      });
      if (raw is Map) {
        final ok = raw['ok'] != false;
        final msg = raw['message']?.toString() ??
            (ok ? 'Файл сохранён в Загрузки' : 'Не удалось сохранить файл');
        return ClientActionResult(ok: ok, message: msg);
      }
      return const ClientActionResult(
        ok: true,
        message: 'Файл сохранён в Загрузки',
      );
    } on PlatformException catch (e) {
      return ClientActionResult(
        ok: false,
        message: e.message ?? 'Ошибка Android: ${e.code}',
      );
    } catch (e) {
      return ClientActionResult(ok: false, message: 'Ошибка сохранения: $e');
    }
  }

  static Future<ClientActionResult> execute(ClientActionItem item) async {
    final action = item.action;
    final params = item.params;

    // Чистые Dart-инструменты (Android / iOS / Desktop)
    if (action == 'manage_files') {
      final res = await manageLocalFiles(
        mode: (params['mode'] ?? 'list').toString(),
        folder: (params['folder'] ?? 'downloads').toString(),
        query: (params['query'] ?? '').toString(),
        limit: params['limit'] is num ? (params['limit'] as num).toInt() : 10,
      );
      return ClientActionResult(
        ok: res.ok,
        message: res.message,
        output: res.output,
        resultPath: res.resultPath,
        resultType: res.resultType,
      );
    }

    if (action == 'process_image') {
      final res = await processLocalImage(
        sourcePath: (params['source_path'] ?? '').toString(),
        maxWidth: params['max_width'] is num
            ? (params['max_width'] as num).toInt()
            : null,
        quality:
            params['quality'] is num ? (params['quality'] as num).toInt() : 80,
        format: (params['format'] ?? 'jpg').toString(),
        grayscale: params['grayscale'] == true,
        rotate: params['rotate'] is num ? (params['rotate'] as num).toInt() : 0,
      );
      return ClientActionResult(
        ok: res.ok,
        message: res.message,
        output: res.output,
        resultPath: res.resultPath,
        resultType: res.resultType,
      );
    }

    if (action == 'manage_archive') {
      final res = await manageLocalArchive(
        mode: (params['mode'] ?? 'list').toString(),
        sourcePath: (params['source_path'] ?? '').toString(),
        outputName: params['output_name']?.toString(),
      );
      return ClientActionResult(
        ok: res.ok,
        message: res.message,
        output: res.output,
        resultPath: res.resultPath,
        resultType: res.resultType,
      );
    }

    if (action == 'run_command') {
      final cmd = (params['command'] ?? '').toString();
      final res = await runLocalCommand(cmd);
      return ClientActionResult(
        ok: res.ok,
        message: res.message,
        output: res.output,
      );
    }

    if (action == 'check_network') {
      final host = (params['host'] ?? '').toString();
      final port =
          (params['port'] is num) ? (params['port'] as num).toInt() : 443;
      final res = await checkLocalNetwork(host, port: port);
      return ClientActionResult(
        ok: res.ok,
        message: res.message,
        output: res.output,
      );
    }

    if (_isAndroid) {
      try {
        final raw = await _channel.invokeMethod<dynamic>(action, params);
        if (raw is Map) {
          final ok = raw['ok'] != false;
          final msg = raw['message']?.toString() ??
              (ok ? 'Выполнено' : 'Не удалось выполнить');
          final output = raw['output']?.toString();
          return ClientActionResult(ok: ok, message: msg, output: output);
        }
        return const ClientActionResult(ok: true, message: 'Выполнено');
      } on MissingPluginException {
        return _executeFallback(action, params);
      } on PlatformException catch (e) {
        return ClientActionResult(
          ok: false,
          message: e.message ?? 'Ошибка Android: ${e.code}',
        );
      } catch (e) {
        return ClientActionResult(ok: false, message: 'Ошибка: $e');
      }
    }

    return _executeFallback(action, params);
  }

  static Future<ClientActionResult> _executeFallback(
    String action,
    Map<String, dynamic> params,
  ) async {
    try {
      switch (action) {
        case 'get_device_status':
          final res = await getDesktopDeviceStatus();
          return ClientActionResult(
            ok: res.ok,
            message: res.message,
            output: res.output,
          );

        case 'open_url':
          final urlStr = (params['url'] ?? '').toString().trim();
          if (urlStr.isEmpty) {
            return const ClientActionResult(ok: false, message: 'Пустая ссылка');
          }
          final uri = Uri.parse(urlStr);
          final launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          return launched
              ? const ClientActionResult(ok: true, message: 'Ссылка открыта')
              : const ClientActionResult(
                  ok: false, message: 'Не удалось открыть ссылку');

        case 'open_maps':
          final query = (params['query'] ?? '').toString().trim();
          if (query.isEmpty) {
            return const ClientActionResult(ok: false, message: 'Пустой адрес');
          }
          final uri = Uri.https('yandex.ru', '/maps/', {'text': query});
          final launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          return launched
              ? const ClientActionResult(ok: true, message: 'Карты открыты')
              : const ClientActionResult(
                  ok: false, message: 'Не удалось открыть карты');

        case 'draft_email':
          final to = (params['to'] ?? '').toString().trim();
          final subject = (params['subject'] ?? '').toString();
          final body = (params['body'] ?? '').toString();
          final uri = Uri(
            scheme: 'mailto',
            path: to,
            queryParameters: {
              if (subject.isNotEmpty) 'subject': subject,
              if (body.isNotEmpty) 'body': body,
            },
          );
          final launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          return launched
              ? const ClientActionResult(
                  ok: true, message: 'Почтовый клиент открыт')
              : const ClientActionResult(
                  ok: false, message: 'Не найден почтовый клиент');

        case 'draft_sms':
          if (!_isAndroid) {
            return const ClientActionResult(
              ok: false,
              message: 'Отправка SMS доступна на Android',
            );
          }
          final phone = (params['phone'] ?? '').toString().trim();
          final body = (params['body'] ?? '').toString();
          final uri = Uri(
            scheme: 'sms',
            path: phone,
            queryParameters: {
              if (body.isNotEmpty) 'body': body,
            },
          );
          final launched = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
          );
          return launched
              ? const ClientActionResult(ok: true, message: 'Черновик SMS открыт')
              : const ClientActionResult(
                  ok: false, message: 'Не удалось открыть SMS');

        case 'set_alarm':
        case 'set_timer':
        case 'create_calendar_event':
        case 'toggle_flashlight':
          return const ClientActionResult(
            ok: false,
            message: 'Доступно на Android (на Linux показан предпросмотр)',
          );

        default:
          return ClientActionResult(
            ok: false,
            message: 'Неизвестное действие: $action',
          );
      }
    } catch (e) {
      return ClientActionResult(ok: false, message: 'Ошибка: $e');
    }
  }
}