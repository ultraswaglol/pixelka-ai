import 'dart:convert';
import 'dart:async';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class AIService {
  final String _n8nChatUrl = AppConfig.chatUrl;
  final String _n8nVisionUrl = AppConfig.visionUrl;
  final String _n8nTtsUrl = AppConfig.ttsUrl;
  final String _apiToken = AppConfig.apiToken;

  Future<String> getResponse(String userMessage, String userId) async {
    if (_n8nChatUrl == 'URL_NOT_FOUND') {
      return "Ошибка: Не найден N8N_CHAT_URL в конфигурации.";
    }
    try {
      final response = await http
          .post(
            Uri.parse(_n8nChatUrl),
            headers: {
              'Content-Type': 'application/json',
              if (_apiToken.isNotEmpty) 'Authorization': _apiToken,
            },
            body: json.encode({
              'text': userMessage,
              'userId': userId,
            }),
          )
          .timeout(const Duration(seconds: 90));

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
          return "Получен корректный, но пустой ответ от сервера.";
        }
      } else {
        debugPrint('Chat API error: ${response.statusCode}');
        debugPrint('Response body: ${response.body}');
        return "Ошибка сервера: ${response.statusCode}";
      }
    } on TimeoutException {
      return "Сервер слишком долго не отвечает. Попробуйте позже.";
    } catch (e) {
      debugPrint('Error sending message to n8n chat endpoint: $e');
      return "Ошибка сети при отправке сообщения.";
    }
  }

  Future<String> getVisionResponse(String imagePath, Uint8List? imageBytes,
      String? prompt, String userId) async {
    if (_n8nVisionUrl == 'URL_NOT_FOUND') {
      return "Ошибка: Не найден N8N_VISION_URL в конфигурации.";
    }

    try {
      final request = http.MultipartRequest('POST', Uri.parse(_n8nVisionUrl));
      if (_apiToken.isNotEmpty) {
        request.headers['Authorization'] = _apiToken;
      }

      if (prompt != null && prompt.isNotEmpty) {
        request.fields['prompt'] = prompt;
      }
      request.fields['userId'] = userId;

      if (kIsWeb && imageBytes != null) {
        request.files.add(http.MultipartFile.fromBytes(
          'file',
          imageBytes,
          filename: 'upload.jpg',
        ));
      } else {
        request.files.add(await http.MultipartFile.fromPath('file', imagePath));
      }

      final streamedResponse =
          await request.send().timeout(const Duration(seconds: 120));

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
          return "Получен пустой ответ от Vision API.";
        }
      } else {
        debugPrint('Vision API error: ${streamedResponse.statusCode}');
        final errorBody = await streamedResponse.stream
            .bytesToString()
            .catchError((_) => "Не удалось прочитать тело ошибки");
        debugPrint('Response body: $errorBody');
        return "Ошибка Vision API: ${streamedResponse.statusCode}";
      }
    } on TimeoutException {
      return "Сервер обработки изображений не отвечает.";
    } catch (e) {
      debugPrint('Error sending image to n8n: $e');
      return "Сетевая ошибка при отправке изображения.";
    }
  }

  Future<Uint8List?> getTtsResponse(String text) async {
    if (_n8nTtsUrl == 'URL_NOT_FOUND') {
      debugPrint("TTS URL not found");
      return null;
    }
    try {
      final response = await http
          .post(
            Uri.parse(_n8nTtsUrl),
            headers: {
              'Content-Type': 'application/json',
              if (_apiToken.isNotEmpty) 'Authorization': _apiToken,
            },
            body: json.encode({'text': text}),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return response.bodyBytes;
      } else {
        debugPrint('TTS API error: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      debugPrint('Error getting TTS response: $e');
      return null;
    }
  }
}
