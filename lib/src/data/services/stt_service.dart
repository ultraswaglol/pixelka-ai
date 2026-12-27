import 'dart:async';
import 'dart:convert';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class SttService {
  final String _sttUrl = AppConfig.sttUrl;

  Future<Map<String, String?>?> getTranscriptionAndResponse(
    String filePath,
    String userId, {
    String chatId = 'default',
    bool think = false,
    bool onlyTranscribe = true,
  }) async {
    if (_sttUrl == 'URL_NOT_FOUND') {
      debugPrint('STT URL not found in config');
      return null;
    }

    final client = http.Client();
    try {
      final authHeader = await AuthService.ensureAuthorizationHeader();
      Uint8List? webAudioBytes;
      if (kIsWeb) {
        final blobResponse = await http.get(Uri.parse(filePath));
        webAudioBytes = blobResponse.bodyBytes;
      }

      Future<http.BaseRequest> buildRequest(Uri uri) async {
        final request = http.MultipartRequest('POST', uri);
        if (authHeader != null) {
          request.headers['Authorization'] = authHeader;
        }
        request.fields['userId'] = userId;
        request.fields['chatId'] = chatId;
        request.fields['think'] = think.toString();
        request.fields['onlyTranscribe'] = onlyTranscribe.toString();

        if (kIsWeb && webAudioBytes != null) {
          request.files.add(http.MultipartFile.fromBytes(
            'file',
            webAudioBytes,
            filename: 'voice_message.webm',
          ));
        } else {
          request.files.add(await http.MultipartFile.fromPath('file', filePath));
        }
        return request;
      }

      final streamedResponse = await ApiEndpointManager.instance.sendStream(
        buildRequest,
        Uri.parse(_sttUrl),
        client,
        primaryConnectTimeout: const Duration(seconds: 25),
        fallbackConnectTimeout: const Duration(seconds: 60),
      );

      if (streamedResponse.statusCode == 200) {
        final responseBody = await streamedResponse.stream
            .bytesToString()
            .timeout(const Duration(seconds: 90));
        final data = json.decode(responseBody);

        if (data != null && data['transcription'] != null) {
          final transcription = data['transcription'].toString();
          final output = data['output']?.toString();
          final imageUrl = data['imageUrl']?.toString();
          final fileUrl = data['fileUrl']?.toString();
          final fileName = data['fileName']?.toString();

          return {
            'transcription': transcription,
            'output': output,
            'imageUrl': imageUrl,
            'fileUrl': fileUrl,
            'fileName': fileName,
          };
        } else {
          debugPrint(
              'Server response is missing transcription. Response: $data');
          return null;
        }
      } else {
        final errorBody = await streamedResponse.stream
            .bytesToString()
            .catchError((_) => 'Failed to read error body');
        debugPrint(
            'STT API error: ${streamedResponse.statusCode}, Body: $errorBody');
        return null;
      }
    } on TimeoutException {
      debugPrint('STT API timeout');
      return null;
    } catch (e) {
      debugPrint('Error getting transcription and response: $e');
      return null;
    } finally {
      client.close();
    }
  }
}