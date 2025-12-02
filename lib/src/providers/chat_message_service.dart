import 'dart:async';
import 'dart:math';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/utils/blob/blob_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:markdown/markdown.dart' as md;

import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import '../data/services/ai_service.dart';
import '../data/services/settings_service.dart';
import '../data/services/stt_service.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';
import 'package:ai_chat/l10n/app_localizations.dart';
import '../data/services/subscription_service.dart';

String _removeEmojis(String text) {
  final emojiRegex = RegExp(
      r'(\u00a9|\u00ae|[\u2000-\u3300]|\ud83c[\ud000-\udfff]|\ud83d[\ud000-\udfff]|\ud83e[\ud000-\udfff])');
  return text.replaceAll(emojiRegex, '');
}

bool _isImageGenerationRequest(String text) {
  final lowerText = text.toLowerCase().trim();
  return lowerText.contains('нарисуй') ||
      lowerText.contains('сгенерируй') ||
      lowerText.contains('создай изображение');
}

class ChatMessageService extends ChangeNotifier {
  final AIService _aiService = AIService();

  ChatSessionService _sessionService;
  SttService _sttService;
  SettingsService _settingsService;
  SubscriptionService _subscriptionService;

  bool _isTyping = false;
  String? _transcriptionStatus;

  final Stopwatch _typingStopwatch = Stopwatch();
  Timer? _stopwatchTimer;
  final ValueNotifier<Duration> typingDurationNotifier =
      ValueNotifier(Duration.zero);

  final _random = Random();
  late final String _interstitialAdUnitId;
  InterstitialAdLoader? _interstitialAdLoader;

  VoidCallback? onLimitReachedCallback;

  bool get isTyping => _isTyping;
  String? get transcriptionStatus => _transcriptionStatus;

  ChatMessageService(
    this._sessionService,
    this._sttService,
    this._settingsService,
    this._subscriptionService,
  ) {
    _interstitialAdUnitId = AppConfig.interstitialAdId;
  }

  void updateDependencies(
    ChatSessionService session,
    SttService stt,
    SettingsService settings,
    SubscriptionService sub,
  ) {
    _sessionService = session;
    _sttService = stt;
    _settingsService = settings;
    _subscriptionService = sub;
  }

  Future<void> _maybeShowInterstitialAd() async {
    if (kIsWeb) return;

    if (_subscriptionService.subscriptionData?.subscriptionLevel != 'Free') {
      return;
    }
    if (_random.nextInt(100) >= 14) {
      return;
    }
    if (_interstitialAdUnitId.isEmpty) {
      debugPrint("[ADS] Interstitial Ad Unit ID is missing config.");
      return;
    }

    try {
      _interstitialAdLoader = await InterstitialAdLoader.create(
        onAdLoaded: (InterstitialAd ad) {
          ad.show();
        },
        onAdFailedToLoad: (AdRequestError error) {
          debugPrint("[ADS] Failed: ${error.description}");
        },
      );
      final adRequestConfiguration =
          AdRequestConfiguration(adUnitId: _interstitialAdUnitId);
      _interstitialAdLoader!
          .loadAd(adRequestConfiguration: adRequestConfiguration);
    } catch (e) {
      debugPrint("[ADS] Error loading interstitial: $e");
    }
  }

  void _updateUsageCounter() {
    _subscriptionService.incrementRequestsUsed();
  }

  void _startTypingTimer() {
    _typingStopwatch.start();
    _stopwatchTimer =
        Timer.periodic(const Duration(milliseconds: 100), (timer) {
      typingDurationNotifier.value = _typingStopwatch.elapsed;
    });
  }

  void _stopTypingTimer() {
    _typingStopwatch.stop();
    _typingStopwatch.reset();
    _stopwatchTimer?.cancel();
    typingDurationNotifier.value = Duration.zero;
  }

  void _setTyping(bool typing) {
    if (_isTyping == typing) return;
    _isTyping = typing;
    if (_isTyping) {
      _startTypingTimer();
    } else {
      _stopTypingTimer();
    }
    notifyListeners();
  }

  void _setTranscriptionStatus(String? status) {
    if (_transcriptionStatus == status) return;
    _transcriptionStatus = status;
    notifyListeners();
  }

  Future<void> handleSendMessage(String text, AppLocalizations l10n) async {
    final chat = _sessionService.currentChat;
    if (text.trim().isEmpty || _isTyping || chat == null) {
      return;
    }

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.text,
        text: text,
        isUserMessage: true,
        timestamp: DateTime.now(),
      ),
      l10n,
    );

    await _maybeShowInterstitialAd();

    _setTyping(true);

    try {
      final aiResponse = await _aiService.getResponse(
          text, _sessionService.authService.userId!);

      _updateUsageCounter();

      await _processAiResponse(aiResponse, chat, l10n, originalPrompt: text);
    } catch (e) {
      await _addErrorMessage(l10n.errorAINetwork);
    } finally {
      _setTyping(false);
    }
  }

  Future<void> sendImageMessage(
    String imagePath,
    Uint8List? imageBytes,
    String? prompt,
    AppLocalizations l10n,
  ) async {
    final chat = _sessionService.currentChat;
    if (chat == null) return;

    final savedImagePath = await _saveImageLocally(imagePath);
    final effectivePath = savedImagePath ?? (kIsWeb ? imagePath : null);

    if (effectivePath == null) {
      await _addErrorMessage(l10n.errorSendImage);
      return;
    }

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.image,
        text: prompt ?? '',
        imagePath: effectivePath,
        isUserMessage: true,
        timestamp: DateTime.now(),
      ),
      l10n,
    );

    await _maybeShowInterstitialAd();

    _setTyping(true);

    try {
      final aiResponseMarkdown = await _aiService.getVisionResponse(
        effectivePath,
        imageBytes,
        prompt,
        _sessionService.authService.userId!,
      );

      _updateUsageCounter();

      await _processTextResponse(aiResponseMarkdown, chat, l10n);
    } catch (e) {
      await _addErrorMessage(l10n.errorImageResponse);
    } finally {
      _setTyping(false);
    }
  }

  Future<void> sendVoiceMessage(String path, AppLocalizations l10n) async {
    final chat = _sessionService.currentChat;
    if (chat == null) {
      await _deleteLocalFile(path);
      return;
    }

    _setTranscriptionStatus(l10n.statusProcessingVoice);
    _setTyping(true);

    Map<String, String?>? response;
    try {
      response = await _sttService.getTranscriptionAndResponse(
          path, _sessionService.authService.userId!);
    } catch (e) {
      await _addErrorMessage(l10n.errorHandleVoice);
    } finally {
      await _deleteLocalFile(path);
      _setTranscriptionStatus(null);
    }

    if (response == null) {
      _setTyping(false);
      return;
    }

    final transcription = response['transcription']!;
    if (transcription.isNotEmpty) {
      await _addMessageToChat(
        ChatMessage(
          type: MessageType.text,
          text: transcription,
          isUserMessage: true,
          timestamp: DateTime.now(),
        ),
        l10n,
      );
    }

    final aiResponse = response['output'];
    final imageUrl = response['imageUrl'];
    final fileUrl = response['fileUrl'];
    final fileName = response['fileName'];

    final bool hasAiResponse =
        aiResponse != null || imageUrl != null || fileUrl != null;

    if (hasAiResponse) {
      _updateUsageCounter();
    }

    bool requiresTTS = false;
    try {
      if (imageUrl != null && imageUrl.isNotEmpty) {
        await _processAiResponse('IMAGE_URL::$imageUrl', chat, l10n,
            originalPrompt: transcription);
      } else if (fileUrl != null &&
          fileUrl.isNotEmpty &&
          fileName != null &&
          fileName.isNotEmpty) {
        await _processAiResponse('FILE_URL::$fileName::$fileUrl', chat, l10n,
            originalPrompt: transcription);
      } else if (aiResponse != null && aiResponse.isNotEmpty) {
        requiresTTS = await _processTextResponse(aiResponse, chat, l10n);
      } else {
        if (transcription.isEmpty) {
          await _addErrorMessage(l10n.errorVoiceResponse);
        }
      }
    } catch (e) {
      await _addErrorMessage(l10n.errorUnknown);
    } finally {
      if (!requiresTTS) {
        _setTyping(false);
      } else {
        Future.delayed(
            const Duration(milliseconds: 200), () => _setTyping(false));
      }
      await _maybeShowInterstitialAd();
    }
  }

  Future<bool> _processTextResponse(
    String aiResponseMarkdown,
    ChatSession chat,
    AppLocalizations l10n,
  ) async {
    if (aiResponseMarkdown.trim().isEmpty) return false;

    if (aiResponseMarkdown.startsWith('LIMIT_REACHED::')) {
      final cleanText =
          aiResponseMarkdown.substring('LIMIT_REACHED::'.length).trim();

      await _addMessageToChat(
        ChatMessage(
          type: MessageType.text,
          text: cleanText,
          isUserMessage: false,
          timestamp: DateTime.now(),
        ),
        l10n,
      );

      onLimitReachedCallback?.call();
      return false;
    }

    final aiResponseHtml = md.markdownToHtml(aiResponseMarkdown,
        inlineSyntaxes: [md.InlineHtmlSyntax()]);
    String? audioPath;
    bool ttsFailed = false;
    bool requiresTTS = false;

    if (_settingsService.responseMode == ResponseMode.voice) {
      requiresTTS = true;
      final cleanText = _removeEmojis(aiResponseMarkdown);
      if (cleanText.trim().isNotEmpty) {
        final audioData = await _aiService.getTtsResponse(cleanText);
        if (audioData != null) {
          audioPath = await _saveAudioFile(audioData);
          if (audioPath == null) ttsFailed = true;
        } else {
          ttsFailed = true;
        }
      } else {
        requiresTTS = false;
      }
    }

    String finalText = aiResponseMarkdown;
    String finalHtml = aiResponseHtml;

    if (ttsFailed && !kIsWeb) {
      finalHtml += l10n.errorTTSHtml;
      finalText += l10n.errorTTS;
    }

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.text,
        text: finalText,
        isUserMessage: false,
        timestamp: DateTime.now(),
        htmlContent: finalHtml,
        audioPath: audioPath,
      ),
      l10n,
    );
    return requiresTTS;
  }

  Future<void> _processAiResponse(
    String aiResponse,
    ChatSession chat,
    AppLocalizations l10n, {
    String? originalPrompt,
  }) async {
    if (aiResponse.startsWith('IMAGE_URL::')) {
      final imageUrl = aiResponse.substring('IMAGE_URL::'.length);
      await _addMessageToChat(
        ChatMessage(
          type: MessageType.generatedImage,
          text: originalPrompt ?? '',
          isUserMessage: false,
          timestamp: DateTime.now(),
          generatedImageUrl: imageUrl,
        ),
        l10n,
      );
    } else if (aiResponse.startsWith('FILE_URL::')) {
      final parts = aiResponse.split('::');
      if (parts.length == 3) {
        final fileName = parts[1];
        final fileUrl = parts[2];
        await _addMessageToChat(
          ChatMessage(
            type: MessageType.file,
            text: originalPrompt ?? '',
            isUserMessage: false,
            timestamp: DateTime.now(),
            fileName: fileName,
            fileUrl: fileUrl,
          ),
          l10n,
        );
      } else {
        await _addErrorMessage(l10n.errorFileLink);
      }
    } else {
      await _processTextResponse(aiResponse, chat, l10n);
    }
  }

  Future<void> _addMessageToChat(
      ChatMessage message, AppLocalizations l10n) async {
    final chat = _sessionService.currentChat;
    if (chat == null) return;

    if (chat.messages.isEmpty &&
        chat.title == l10n.newChat &&
        message.isUserMessage &&
        message.type == MessageType.text &&
        message.text.isNotEmpty &&
        !_isImageGenerationRequest(message.text)) {
      final newTitle = message.text.length > 30
          ? '${message.text.substring(0, 27)}...'
          : message.text;
      await _sessionService.renameChat(chat.id, newTitle);
    }
    chat.messages.add(message);

    await chat.save();

    _sessionService.notifyListeners();
  }

  Future<void> _addErrorMessage(String errorText) async {
    final chat = _sessionService.currentChat;
    if (chat != null) {
      chat.messages.add(ChatMessage(
        text: errorText,
        isUserMessage: false,
        timestamp: DateTime.now(),
        type: MessageType.text,
      ));
      await chat.save();
      _sessionService.notifyListeners();
    }
  }

  Future<String?> _saveAudioFile(Uint8List audioData) async {
    return await saveAudioBytes(audioData);
  }

  Future<String?> _saveImageLocally(String imagePath) async {
    return imagePath;
  }

  Future<void> _deleteLocalFile(String path) async {
    return;
  }

  @override
  void dispose() {
    _stopwatchTimer?.cancel();
    typingDurationNotifier.dispose();
    _interstitialAdLoader?.cancelLoading();
    super.dispose();
  }
}
