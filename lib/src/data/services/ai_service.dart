import 'dart:async';
import 'dart:convert';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/models/agent_event.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  const ApiException(this.message);

  @override
  String toString() => message;
}

class QuotaExceededException extends ApiException {
  final Map<String, dynamic>? quotaJson;
  const QuotaExceededException(super.message, {this.quotaJson});
}

class AIService {
  final String _chatUrl = AppConfig.chatUrl;
  final String _chatStreamUrl = AppConfig.chatStreamUrl;
  final String _toolResultUrl = AppConfig.toolResultUrl;
  final String _visionUrl = AppConfig.visionUrl;
  final String _ttsUrl = AppConfig.ttsUrl;

  Future<Map<String, String>> _authHeaders({
    bool jsonContent = false,
    bool sseAccept = false,
    bool forceRefresh = false,
  }) async {
    final auth = await AuthService.ensureAuthorizationHeader(
      forceRefresh: forceRefresh,
    );
    return {
      if (jsonContent) 'Content-Type': 'application/json',
      if (sseAccept) 'Accept': 'text/event-stream',
      'Authorization': ?auth,
    };
  }

  String _currentPlatform() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.fuchsia:
        return 'linux';
    }
  }

  ApiException _buildServerException(int statusCode, String body) {
    try {
      final decoded = json.decode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (statusCode == 429 && detail is Map<String, dynamic>) {
          if (detail['code'] == 'daily_limit_reached') {
            final msg = detail['message']?.toString().trim();
            final rawQuota = detail['quota'];
            return QuotaExceededException(
              (msg != null && msg.isNotEmpty)
                  ? msg
                  : 'Дневной лимит запросов исчерпан.',
              quotaJson: rawQuota is Map
                  ? Map<String, dynamic>.from(rawQuota)
                  : null,
            );
          }
        }
        if (detail is Map<String, dynamic> && detail['message'] != null) {
          return ApiException(detail['message'].toString().trim());
        }
        final err = detail ?? decoded['error'];
        if (err != null && err.toString().trim().isNotEmpty) {
          return ApiException(err.toString().trim());
        }
      }
    } catch (_) {}
    return ApiException('Ошибка сервера: $statusCode');
  }

  String _extractServerError(int statusCode, String body) {
    return _buildServerException(statusCode, body).message;
  }

  Uri _resolveFileStreamUri() {
    final streamUri = Uri.parse(_chatStreamUrl);
    if (streamUri.path.endsWith('/chat/stream')) {
      return streamUri.replace(
        path: streamUri.path.replaceFirst(
          RegExp(r'/chat/stream$'),
          '/chat/file/stream',
        ),
      );
    }
    return streamUri.resolve('/api/v1/chat/file/stream');
  }

  Uri _resolvePopTurnUri() {
    if (_chatUrl != 'URL_NOT_FOUND') {
      final uri = Uri.parse(_chatUrl);
      if (uri.path.endsWith('/chat')) {
        return uri.replace(path: '${uri.path}/pop_last_turn');
      }
      return uri.resolve('/api/v1/chat/pop_last_turn');
    }
    return Uri.parse(_chatStreamUrl).resolve('/api/v1/chat/pop_last_turn');
  }

  Future<void> popLastTurn(
    String userId,
    String chatId, {
    int count = 1,
  }) async {
    if (count <= 0) return;
    if (_chatUrl == 'URL_NOT_FOUND' && _chatStreamUrl == 'URL_NOT_FOUND') return;
    try {
      final headers = await _authHeaders(jsonContent: true);
      final body = json.encode({
        'userId': userId,
        'chatId': chatId,
        'count': count,
      });
      await ApiEndpointManager.instance.runHttp(
        (uri) => http.post(uri, headers: headers, body: body),
        _resolvePopTurnUri(),
        primaryTimeout: const Duration(seconds: 5),
        fallbackTimeout: const Duration(seconds: 8),
      );
    } catch (e) {
      debugPrint('popLastTurn ignored error: $e');
    }
  }

  Uri _resolveVisionStreamUri() {
    if (_visionUrl != 'URL_NOT_FOUND') {
      final uri = Uri.parse(_visionUrl);
      if (uri.path.endsWith('/vision/stream')) {
        return uri;
      }
      if (uri.path.endsWith('/vision')) {
        return uri.replace(path: '${uri.path}/stream');
      }
      return uri;
    }
    if (_chatStreamUrl != 'URL_NOT_FOUND') {
      return Uri.parse(_chatStreamUrl).resolve('/api/v1/vision/stream');
    }
    throw const ApiException('Не найден URL Vision API в конфигурации.');
  }

  Stream<AgentEvent> _parseStreamedResponse(
    http.StreamedResponse streamedResponse,
  ) async* {
    final contentType =
        (streamedResponse.headers['content-type'] ?? '').toLowerCase();

    if (contentType.contains('application/json')) {
      final body = await streamedResponse.stream.bytesToString();
      final decoded = json.decode(body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['error'] != null) {
          throw ApiException(decoded['error'].toString());
        }
        if (decoded['detail'] != null) {
          throw ApiException(decoded['detail'].toString());
        }
        final output = decoded['output']?.toString();
        if (output != null && output.isNotEmpty) {
          yield TextDeltaEvent(output);
        }
      }
      return;
    }

    final lines = streamedResponse.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());

    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty) continue;
      if (payload == '[DONE]') break;

      try {
        final decoded = json.decode(payload);
        if (decoded is! Map<String, dynamic>) continue;

        if (decoded['error'] != null) {
          throw ApiException(decoded['error'].toString());
        }

        final type = decoded['type']?.toString();
        switch (type) {
          case 'thinking':
            final t = decoded['thinking']?.toString();
            if (t != null && t.isNotEmpty) yield ThinkingEvent(t);
          case 'delta':
            final d = decoded['delta']?.toString();
            if (d != null && d.isNotEmpty) yield TextDeltaEvent(d);
          case 'tool_start':
            yield ToolStartEvent(
              id: decoded['id']?.toString() ?? '',
              name: decoded['name']?.toString() ?? 'tool',
              label: decoded['label']?.toString() ??
                  decoded['name']?.toString() ??
                  'Инструмент',
              args: decoded['args'] is Map<String, dynamic>
                  ? decoded['args'] as Map<String, dynamic>
                  : const {},
            );
          case 'tool_end':
            yield ToolEndEvent(
              id: decoded['id']?.toString() ?? '',
              name: decoded['name']?.toString() ?? 'tool',
              label: decoded['label']?.toString() ??
                  decoded['name']?.toString() ??
                  'Инструмент',
              summary: decoded['summary']?.toString() ?? '',
              ok: decoded['ok'] != false,
            );
          case 'client_action':
            yield ClientActionEvent(
              id: decoded['id']?.toString() ?? '',
              action: decoded['action']?.toString() ?? '',
              title: decoded['title']?.toString() ?? 'Действие на устройстве',
              subtitle: decoded['subtitle']?.toString() ?? '',
              params: decoded['params'] is Map
                  ? Map<String, dynamic>.from(decoded['params'] as Map)
                  : const {},
              requiresConfirmation: decoded['requiresConfirmation'] != false,
              awaitsResult: decoded['awaitsResult'] == true,
              runId: decoded['run_id']?.toString(),
              callId: decoded['call_id']?.toString(),
            );
          case 'awaiting_tool_result':
            final rid = decoded['run_id']?.toString() ?? '';
            if (rid.isNotEmpty) {
              yield AwaitingToolResultEvent(
                runId: rid,
                callId: decoded['call_id']?.toString() ?? '',
                toolName: decoded['tool_name']?.toString() ?? '',
              );
            }
          case 'meta':
            break;
          case 'file':
            final fileName = decoded['fileName']?.toString() ?? 'file';
            final fileUrl = decoded['fileUrl']?.toString() ?? '';
            if (fileUrl.isNotEmpty) {
              yield FileGeneratedEvent(fileName: fileName, fileUrl: fileUrl);
            }
          default:
            final thinking = decoded['thinking']?.toString();
            final delta = decoded['delta']?.toString();
            if (thinking != null && thinking.isNotEmpty) {
              yield ThinkingEvent(thinking);
            }
            if (delta != null && delta.isNotEmpty) {
              yield TextDeltaEvent(delta);
            }
        }
      } on FormatException {
        continue;
      }
    }
  }

  Stream<AgentEvent> streamResponse(
    String userMessage,
    String userId,
    String chatId, {
    bool think = false,
    bool autoExecute = false,
    bool supportsToolResult = false,
    List<Map<String, String>>? history,
  }) async* {
    if (_chatStreamUrl == 'URL_NOT_FOUND') {
      throw const ApiException('Не найден URL бэкенда чата в конфигурации.');
    }

    final payload = json.encode({
      'text': userMessage,
      'userId': userId,
      'chatId': chatId,
      'think': think,
      'platform': _currentPlatform(),
      'autoExecute': autoExecute,
      'supportsToolResult': supportsToolResult,
      'tzOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes,
      if (history != null && history.isNotEmpty) 'history': history,
    });

    final primaryUri = Uri.parse(_chatStreamUrl);
    final client = http.Client();
    try {
      Future<http.StreamedResponse> sendOnce({bool forceRefresh = false}) async {
        final headers = await _authHeaders(
          jsonContent: true,
          sseAccept: true,
          forceRefresh: forceRefresh,
        );
        return ApiEndpointManager.instance.sendStream(
          (uri) async {
            final request = http.Request('POST', uri);
            request.headers.addAll(headers);
            request.body = payload;
            return request;
          },
          primaryUri,
          client,
          primaryConnectTimeout: const Duration(seconds: 12),
          fallbackConnectTimeout: const Duration(seconds: 180),
        );
      }

      var streamedResponse = await sendOnce();
      if (streamedResponse.statusCode == 401) {
        await streamedResponse.stream.drain<void>();
        streamedResponse = await sendOnce(forceRefresh: true);
      }

      if (streamedResponse.statusCode != 200) {
        final errBody = await streamedResponse.stream.bytesToString();
        debugPrint(
            'Stream Chat API error: ${streamedResponse.statusCode} | $errBody');
        throw _buildServerException(streamedResponse.statusCode, errBody);
      }

      yield* _parseStreamedResponse(streamedResponse);
    } finally {
      client.close();
    }
  }

  Stream<AgentEvent> streamToolResult({
    required String runId,
    required String callId,
    required dynamic result,
    required String userId,
  }) async* {
    final client = http.Client();
    try {
      // Stick to whichever server (primary or fallback) initiated this run_id.
      final targetUri =
          ApiEndpointManager.instance.activeUri(Uri.parse(_toolResultUrl));
      final request = http.Request('POST', targetUri);
      request.headers.addAll(await _authHeaders(
        jsonContent: true,
        sseAccept: true,
      ));
      request.body = json.encode({
        'run_id': runId,
        'call_id': callId,
        'result': result,
        'userId': userId,
      });

      final streamedResponse =
          await client.send(request).timeout(const Duration(seconds: 180));

      if (streamedResponse.statusCode != 200) {
        final errBody = await streamedResponse.stream.bytesToString();
        debugPrint(
            'Stream ToolResult API error: ${streamedResponse.statusCode} | $errBody');
        throw _buildServerException(streamedResponse.statusCode, errBody);
      }

      yield* _parseStreamedResponse(streamedResponse);
    } finally {
      client.close();
    }
  }

  Stream<AgentEvent> streamFileResponse({
    String? filePath,
    Uint8List? fileBytes,
    required String fileName,
    String? prompt,
    required String userId,
    required String chatId,
    bool think = false,
    bool autoExecute = false,
    List<Map<String, String>>? history,
  }) async* {
    if (_chatStreamUrl == 'URL_NOT_FOUND') {
      throw const ApiException('Не найден URL бэкенда чата в конфигурации.');
    }

    final primaryUri = _resolveFileStreamUri();
    final historyJson =
        (history != null && history.isNotEmpty) ? json.encode(history) : null;
    final client = http.Client();
    try {
      Future<http.StreamedResponse> sendOnce({bool forceRefresh = false}) async {
        final headers = await _authHeaders(
          sseAccept: true,
          forceRefresh: forceRefresh,
        );
        return ApiEndpointManager.instance.sendStream(
          (uri) async {
            final request = http.MultipartRequest('POST', uri);
            request.headers.addAll(headers);
            request.fields['userId'] = userId;
            request.fields['chatId'] = chatId;
            request.fields['think'] = think.toString();
            request.fields['platform'] = _currentPlatform();
            request.fields['autoExecute'] = autoExecute.toString();
            if (prompt != null && prompt.isNotEmpty) {
              request.fields['prompt'] = prompt;
            }
            if (historyJson != null) {
              request.fields['history'] = historyJson;
            }

            if ((kIsWeb || filePath == null) && fileBytes != null) {
              request.files.add(http.MultipartFile.fromBytes(
                'file',
                fileBytes,
                filename: fileName,
              ));
            } else if (filePath != null) {
              request.files.add(await http.MultipartFile.fromPath(
                'file',
                filePath,
                filename: fileName,
              ));
            } else {
              throw const ApiException('Не удалось загрузить данные файла.');
            }
            return request;
          },
          primaryUri,
          client,
          primaryConnectTimeout: const Duration(seconds: 20),
          fallbackConnectTimeout: const Duration(seconds: 180),
        );
      }

      var streamedResponse = await sendOnce();
      if (streamedResponse.statusCode == 401) {
        await streamedResponse.stream.drain<void>();
        streamedResponse = await sendOnce(forceRefresh: true);
      }

      if (streamedResponse.statusCode != 200) {
        final errBody = await streamedResponse.stream.bytesToString();
        debugPrint(
            'Stream File API error: ${streamedResponse.statusCode} | $errBody');
        throw _buildServerException(streamedResponse.statusCode, errBody);
      }

      yield* _parseStreamedResponse(streamedResponse);
    } finally {
      client.close();
    }
  }

  Stream<AgentEvent> streamVisionResponse({
    required String imagePath,
    Uint8List? imageBytes,
    String? prompt,
    required String userId,
    required String chatId,
    bool think = false,
    bool autoExecute = false,
    List<Map<String, String>>? history,
  }) async* {
    final primaryUri = _resolveVisionStreamUri();
    final historyJson =
        (history != null && history.isNotEmpty) ? json.encode(history) : null;
    final client = http.Client();
    try {
      Future<http.StreamedResponse> sendOnce({bool forceRefresh = false}) async {
        final headers = await _authHeaders(
          sseAccept: true,
          forceRefresh: forceRefresh,
        );
        return ApiEndpointManager.instance.sendStream(
          (uri) async {
            final request = http.MultipartRequest('POST', uri);
            request.headers.addAll(headers);
            request.fields['userId'] = userId;
            request.fields['chatId'] = chatId;
            request.fields['think'] = think.toString();
            request.fields['platform'] = _currentPlatform();
            request.fields['autoExecute'] = autoExecute.toString();
            if (prompt != null && prompt.isNotEmpty) {
              request.fields['prompt'] = prompt;
            }
            if (historyJson != null) {
              request.fields['history'] = historyJson;
            }

            if (kIsWeb && imageBytes != null) {
              request.files.add(http.MultipartFile.fromBytes(
                'file',
                imageBytes,
                filename: 'upload.jpg',
              ));
            } else if (imagePath.isNotEmpty) {
              request.files.add(await http.MultipartFile.fromPath('file', imagePath));
            } else if (imageBytes != null) {
              request.files.add(http.MultipartFile.fromBytes(
                'file',
                imageBytes,
                filename: 'upload.jpg',
              ));
            } else {
              throw const ApiException('Не удалось загрузить данные изображения.');
            }
            return request;
          },
          primaryUri,
          client,
          primaryConnectTimeout: const Duration(seconds: 20),
          fallbackConnectTimeout: const Duration(seconds: 180),
        );
      }

      var streamedResponse = await sendOnce();
      if (streamedResponse.statusCode == 401) {
        await streamedResponse.stream.drain<void>();
        streamedResponse = await sendOnce(forceRefresh: true);
      }

      if (streamedResponse.statusCode != 200) {
        final errBody = await streamedResponse.stream.bytesToString();
        debugPrint(
            'Stream Vision API error: ${streamedResponse.statusCode} | $errBody');
        throw _buildServerException(streamedResponse.statusCode, errBody);
      }

      yield* _parseStreamedResponse(streamedResponse);
    } finally {
      client.close();
    }
  }

  Future<String> getResponse(
    String userMessage,
    String userId, {
    String chatId = 'default',
    bool think = false,
    bool autoExecute = false,
    List<Map<String, String>>? history,
  }) async {
    if (_chatUrl == 'URL_NOT_FOUND') {
      return 'Ошибка: Не найден N8N_CHAT_URL в конфигурации.';
    }
    try {
      final headers = await _authHeaders(jsonContent: true);
      final body = json.encode({
        'text': userMessage,
        'userId': userId,
        'chatId': chatId,
        'think': think,
        'platform': _currentPlatform(),
        'autoExecute': autoExecute,
        if (history != null && history.isNotEmpty) 'history': history,
      });
      final response = await ApiEndpointManager.instance.runHttp(
        (uri) => http.post(uri, headers: headers, body: body),
        Uri.parse(_chatUrl),
        primaryTimeout: const Duration(seconds: 45),
        fallbackTimeout: const Duration(seconds: 180),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data != null &&
            data['output'] != null &&
            data['output'].toString().trim().isNotEmpty) {
          return data['output'].toString();
        } else if (data != null &&
            data['imageUrl'] != null &&
            data['imageUrl'].toString().isNotEmpty) {
          return 'IMAGE_URL::${data['imageUrl'].toString()}';
        } else if (data != null &&
            data['fileUrl'] != null &&
            data['fileUrl'].toString().isNotEmpty &&
            data['fileName'] != null &&
            data['fileName'].toString().isNotEmpty) {
          return 'FILE_URL::${data['fileName'].toString()}::${data['fileUrl'].toString()}';
        } else {
          return 'Получен корректный, но пустой ответ от сервера.';
        }
      } else {
        debugPrint('Chat API error: ${response.statusCode}');
        return _extractServerError(response.statusCode, response.body);
      }
    } on TimeoutException {
      return 'Сервер слишком долго не отвечает. Попробуйте позже.';
    } catch (e) {
      debugPrint('Error sending message to chat endpoint: $e');
      return 'Ошибка сети при отправке сообщения.';
    }
  }

  Future<String> getVisionResponse(
    String imagePath,
    Uint8List? imageBytes,
    String? prompt,
    String userId, {
    String chatId = 'default',
    bool think = false,
    bool autoExecute = false,
  }) async {
    if (_visionUrl == 'URL_NOT_FOUND') {
      return 'Ошибка: Не найден N8N_VISION_URL в конфигурации.';
    }

    final client = http.Client();
    try {
      final headers = await _authHeaders();
      final streamedResponse = await ApiEndpointManager.instance.sendStream(
        (uri) async {
          final request = http.MultipartRequest('POST', uri);
          request.headers.addAll(headers);
          if (prompt != null && prompt.isNotEmpty) {
            request.fields['prompt'] = prompt;
          }
          request.fields['userId'] = userId;
          request.fields['chatId'] = chatId;
          request.fields['think'] = think.toString();
          request.fields['platform'] = _currentPlatform();
          request.fields['autoExecute'] = autoExecute.toString();

          if (kIsWeb && imageBytes != null) {
            request.files.add(http.MultipartFile.fromBytes(
              'file',
              imageBytes,
              filename: 'upload.jpg',
            ));
          } else {
            request.files.add(await http.MultipartFile.fromPath('file', imagePath));
          }
          return request;
        },
        Uri.parse(_visionUrl),
        client,
        primaryConnectTimeout: const Duration(seconds: 25),
        fallbackConnectTimeout: const Duration(seconds: 120),
      );

      if (streamedResponse.statusCode == 200) {
        final responseBody = await streamedResponse.stream
            .bytesToString()
            .timeout(const Duration(seconds: 90));
        final data = json.decode(responseBody);

        if (data != null &&
            data['output'] != null &&
            data['output'].toString().trim().isNotEmpty) {
          return data['output'].toString();
        } else {
          return 'Получен пустой ответ от Vision API.';
        }
      } else {
        final errorBody = await streamedResponse.stream
            .bytesToString()
            .catchError((_) => '');
        return _extractServerError(streamedResponse.statusCode, errorBody);
      }
    } on TimeoutException {
      return 'Сервер обработки изображений не отвечает.';
    } catch (e) {
      debugPrint('Error sending image: $e');
      return 'Сетевая ошибка при отправке изображения.';
    } finally {
      client.close();
    }
  }

  Future<Uint8List?> getTtsResponse(String text) async {
    if (_ttsUrl == 'URL_NOT_FOUND') {
      debugPrint('TTS URL not found');
      return null;
    }
    try {
      final headers = await _authHeaders(jsonContent: true);
      final body = json.encode({'text': text});
      final response = await ApiEndpointManager.instance.runHttp(
        (uri) => http.post(uri, headers: headers, body: body),
        Uri.parse(_ttsUrl),
        primaryTimeout: const Duration(seconds: 18),
        fallbackTimeout: const Duration(seconds: 45),
      );

      if (response.statusCode == 200) {
        return response.bodyBytes;
      } else {
        debugPrint('TTS API error: ${response.statusCode} | ${response.body}');
        return null;
      }
    } catch (e) {
      debugPrint('Error getting TTS response: $e');
      return null;
    }
  }
}