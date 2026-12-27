import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:ai_chat/l10n/app_localizations.dart';
import 'package:ai_chat/src/agent/client_tool_registry.dart';
import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/ads/ad_service.dart';
import 'package:ai_chat/src/models/agent_event.dart';
import 'package:ai_chat/src/providers/chat_session_service.dart';
import 'package:ai_chat/src/utils/blob/blob_helper.dart';
import 'package:flutter/foundation.dart';

import '../data/services/ai_service.dart';
import '../data/services/settings_service.dart';
import '../data/services/stt_service.dart';
import '../models/chat_message.dart';
import '../models/chat_session.dart';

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

String _basename(String fullPath) {
  final parts = fullPath.split(RegExp(r'[/\\]'));
  return parts.isNotEmpty ? parts.last : fullPath;
}

final List<RegExp> _dangerousCommandPatterns = [
  RegExp(r'\bsudo\b'),
  RegExp(r'\bdoas\b'),
  RegExp(r'\bsu\b'),
  RegExp(r'\brm\s+-[a-z]*[rf]'),
  RegExp(r'\bmkfs\b'),
  RegExp(r'\bdd\s+if='),
  RegExp(r'\bshred\b'),
  RegExp(r'\bshutdown\b'),
  RegExp(r'\breboot\b'),
  RegExp(r'\bpoweroff\b'),
  RegExp(r'\bhalt\b'),
  RegExp(r'\binit\s+[06]\b'),
  RegExp(r':\(\)\s*\{'),
  RegExp(r'>\s*/dev/'),
  RegExp(r'\bchmod\s+-R\s+777\s+/'),
  RegExp(r'\b(curl|wget)\b.*\|\s*(sh|bash)\b'),
];

bool _requiresManualApproval(ClientActionItem item) {
  if (item.action != 'run_command') return false;
  final cmd = (item.params['command'] ?? item.subtitle).toString().toLowerCase();
  return _dangerousCommandPatterns.any((pattern) => pattern.hasMatch(cmd));
}

String _buildContinuationPrompt(
  List<({ClientActionItem item, String output})> results,
) {
  final fence = '`' * 3;
  final parts = results.map((entry) {
    final item = entry.item;
    final header = item.action == 'run_command'
        ? 'Выполнена команда `${item.params['command'] ?? item.subtitle}`.'
        : 'Выполнено действие «${item.title}».';
    return '$header\nВывод:\n$fence\n${entry.output}\n$fence';
  }).join('\n\n');

  return '$parts\n\n'
      'Если для полного решения задачи пользователя нужен ещё один шаг — сразу вызови '
      'следующий инструмент без вопросов. Если данных уже достаточно — дай один понятный '
      'ответ простым человеческим языком без лишнего жаргона.';
}

String _stripInternalBubbleTags(String raw) {
  return raw
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '')
      .replaceAll(RegExp(r'<tools>[\s\S]*?</tools>'), '')
      .replaceAll(RegExp(r'<actions>[\s\S]*?</actions>'), '')
      .replaceAll(RegExp(r'<turns>\d+</turns>'), '')
      .replaceAll(RegExp(r'<elapsed>\d+</elapsed>'), '')
      .trim();
}

List<Map<String, String>> _buildClientHistory(
  ChatSession chat, {
  int maxMessages = 14,
}) {
  final out = <Map<String, String>>[];
  for (final msg in chat.messages) {
    final clean = _stripInternalBubbleTags(msg.text);
    String content = clean;
    if (content.isEmpty) {
      if (msg.type == MessageType.image) {
        content = '[Изображение]';
      } else if (msg.type == MessageType.file && msg.fileName != null) {
        content = '[Файл: ${msg.fileName}]';
      } else {
        continue;
      }
    }
    if (content.length > 2000) {
      content = content.substring(0, 2000);
    }
    out.add({
      'role': msg.isUserMessage ? 'user' : 'assistant',
      'content': content,
    });
  }
  if (out.length > maxMessages) {
    return out.sublist(out.length - maxMessages);
  }
  return out;
}

int _extractBackendTurns(String raw) {
  final match = RegExp(r'<turns>(\d+)</turns>').firstMatch(raw);
  if (match != null) {
    final parsed = int.tryParse(match.group(1)!);
    if (parsed != null && parsed > 0) return parsed;
  }
  return 1;
}

({
  int elapsedMs,
  int backendTurns,
  String thinking,
  List<Map<String, dynamic>> toolSteps,
  List<ClientActionItem> clientActions,
}) _parseExistingBubbleState(String raw) {
  int elapsedMs = 0;
  int backendTurns = _extractBackendTurns(raw);
  String thinking = '';
  final toolSteps = <Map<String, dynamic>>[];
  final clientActions = <ClientActionItem>[];

  final genMatch = RegExp(r'<gen_ms>(\d+)</gen_ms>').firstMatch(raw);
  if (genMatch != null) {
    elapsedMs = int.tryParse(genMatch.group(1)!) ?? 0;
  }

  final thinkMatch = RegExp(r'<think>([\s\S]*?)</think>').firstMatch(raw);
  if (thinkMatch != null) {
    thinking = thinkMatch.group(1) ?? '';
  }

  final stepsMatch =
      RegExp(r'<agent_steps>([\s\S]*?)</agent_steps>').firstMatch(raw);
  if (stepsMatch != null) {
    try {
      final decoded = json.decode(stepsMatch.group(1)!);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            toolSteps.add(Map<String, dynamic>.from(item));
          }
        }
      }
    } catch (_) {}
  }

  final actionsMatch =
      RegExp(r'<client_actions>([\s\S]*?)</client_actions>').firstMatch(raw);
  if (actionsMatch != null) {
    try {
      final decoded = json.decode(actionsMatch.group(1)!);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            clientActions.add(
              ClientActionItem.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
    } catch (_) {}
  }

  return (
    elapsedMs: elapsedMs,
    backendTurns: backendTurns,
    thinking: thinking,
    toolSteps: toolSteps,
    clientActions: clientActions,
  );
}

class ChatMessageService extends ChangeNotifier {
  static const int _maxAutoFollowupDepth = 5;

  final AIService _aiService = AIService();

  ChatSessionService _sessionService;
  SttService _sttService;
  SettingsService _settingsService;

  bool _isTyping = false;
  bool _isWaitingFirstToken = false;
  String? _transcriptionStatus;
  StreamSubscription<AgentEvent>? _activeStreamSub;
  Future<void> Function()? _cancelActiveStream;

  final Stopwatch _typingStopwatch = Stopwatch();
  Timer? _stopwatchTimer;
  final ValueNotifier<Duration> typingDurationNotifier =
      ValueNotifier(Duration.zero);

  final _random = Random();
  late final String _interstitialAdUnitId;
  InterstitialAdLoader? _interstitialAdLoader;

  bool get isTyping => _isTyping;
  bool get isWaitingFirstToken => _isWaitingFirstToken;
  String? get transcriptionStatus => _transcriptionStatus;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  ChatMessageService(
    this._sessionService,
    this._sttService,
    this._settingsService,
  ) {
    _interstitialAdUnitId = AppConfig.interstitialAdId;
  }

  void updateDependencies(
    ChatSessionService session,
    SttService stt,
    SettingsService settings,
  ) {
    _sessionService = session;
    _sttService = stt;
    _settingsService = settings;
  }

  Future<ChatSession?> _ensureActiveChat(AppLocalizations l10n) async {
    var chat = _sessionService.currentChat;
    if (chat == null) {
      await _sessionService.createNewChat(l10n.newChat);
      chat = _sessionService.currentChat;
    }
    return chat;
  }

  /// Подставляет реальный путь последнего фото или файла в чате вместо
  /// алиасов `last_image` / `last_file` (или пустого `source_path`).
  ClientActionItem resolveClientAction(ClientActionItem item) {
    final chat = _sessionService.currentChat;
    if (chat == null) return item;

    if (item.action == 'process_image') {
      final raw = (item.params['source_path'] ?? '').toString().trim();
      final needsResolve = raw.isEmpty ||
          raw == 'last_image' ||
          (!raw.contains('/') && !raw.contains('\\'));
      if (needsResolve) {
        String? found;
        for (int i = chat.messages.length - 1; i >= 0; i--) {
          final msg = chat.messages[i];
          if (msg.type == MessageType.image &&
              msg.imagePath != null &&
              msg.imagePath!.isNotEmpty) {
            if (raw.isEmpty ||
                raw == 'last_image' ||
                _basename(msg.imagePath!).toLowerCase() == raw.toLowerCase()) {
              found = msg.imagePath;
              break;
            }
            found ??= msg.imagePath;
          }
        }
        if (found != null) {
          final nextParams = Map<String, dynamic>.from(item.params);
          nextParams['source_path'] = found;
          return ClientActionItem(
            id: item.id,
            action: item.action,
            title: item.title,
            subtitle: item.subtitle,
            params: nextParams,
            requiresConfirmation: item.requiresConfirmation,
            status: item.status,
            resultMessage: item.resultMessage,
            output: item.output,
          );
        }
      }
    }

    if (item.action == 'manage_archive') {
      final raw = (item.params['source_path'] ?? '').toString().trim();
      final needsResolve = raw.isEmpty ||
          raw == 'last_file' ||
          (!raw.contains('/') && !raw.contains('\\'));
      if (needsResolve) {
        String? found;
        for (int i = chat.messages.length - 1; i >= 0; i--) {
          final msg = chat.messages[i];
          if (msg.type == MessageType.file &&
              msg.fileUrl != null &&
              msg.fileUrl!.isNotEmpty &&
              !msg.fileUrl!.startsWith('http://') &&
              !msg.fileUrl!.startsWith('https://')) {
            final name = msg.fileName ?? _basename(msg.fileUrl!);
            if (raw.isEmpty ||
                raw == 'last_file' ||
                name.toLowerCase() == raw.toLowerCase()) {
              found = msg.fileUrl;
              break;
            }
            found ??= msg.fileUrl;
          } else if (msg.type == MessageType.image &&
              msg.imagePath != null &&
              msg.imagePath!.isNotEmpty &&
              (raw == 'last_file' || raw.isEmpty) &&
              item.params['mode'] == 'create') {
            found ??= msg.imagePath;
          }
        }
        if (found != null) {
          final nextParams = Map<String, dynamic>.from(item.params);
          nextParams['source_path'] = found;
          return ClientActionItem(
            id: item.id,
            action: item.action,
            title: item.title,
            subtitle: item.subtitle,
            params: nextParams,
            requiresConfirmation: item.requiresConfirmation,
            status: item.status,
            resultMessage: item.resultMessage,
            output: item.output,
          );
        }
      }
    }

    return item;
  }

  Future<void> _attachActionResultMedia(
    ClientActionResult result,
    AppLocalizations l10n,
  ) async {
    final path = result.resultPath;
    if (!result.ok || path == null || path.isEmpty) return;

    if (result.resultType == 'image') {
      await _addMessageToChat(
        ChatMessage(
          type: MessageType.image,
          text: '',
          isUserMessage: false,
          timestamp: DateTime.now(),
          imagePath: path,
        ),
        l10n,
      );
    } else if (result.resultType == 'file' &&
        path.toLowerCase().endsWith('.zip')) {
      await _addMessageToChat(
        ChatMessage(
          type: MessageType.file,
          text: '',
          isUserMessage: false,
          timestamp: DateTime.now(),
          fileName: _basename(path),
          fileUrl: path,
        ),
        l10n,
      );
    }
  }

  Future<void> handleManualActionExecuted(
    ClientActionItem updated,
    ClientActionResult result,
    AppLocalizations l10n,
  ) async {
    await _attachActionResultMedia(result, l10n);
    final out = result.output?.trim();
    if (out != null && out.isNotEmpty) {
      await submitClientActionResult(updated, out, l10n);
    }
  }

  Future<void> updateMessageText(ChatMessage original, String newText) async {
    final chat = _sessionService.currentChat;
    if (chat == null) return;
    final idx = chat.messages.indexOf(original);
    if (idx == -1) return;

    chat.messages[idx] = ChatMessage(
      text: newText,
      isUserMessage: original.isUserMessage,
      timestamp: original.timestamp,
      htmlContent: original.htmlContent,
      type: original.type,
      imagePath: original.imagePath,
      audioPath: original.audioPath,
      generatedImageUrl: original.generatedImageUrl,
      fileUrl: original.fileUrl,
      fileName: original.fileName,
    );
    await chat.save();
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _sessionService.notifyListeners();
  }

  /// Бесшумно передаёт вывод клиентского действия агенту без создания
  /// отдельного сообщения от лица пользователя.
  /// Если карточка находится в последнем сообщении чата — продолжает прямо в нём.
  Future<void> submitClientActionResult(
    ClientActionItem item,
    String output,
    AppLocalizations l10n,
  ) async {
    final cleanOutput = output.trim();
    if (_isTyping || cleanOutput.isEmpty) return;

    final chat = _sessionService.currentChat;
    final userId = _sessionService.authService.userId;
    if (chat == null || userId == null) return;

    int? resumeIndex;
    if (chat.messages.isNotEmpty) {
      final lastIdx = chat.messages.length - 1;
      final lastMsg = chat.messages[lastIdx];
      if (!lastMsg.isUserMessage &&
          lastMsg.type == MessageType.text &&
          lastMsg.text.contains('"id":"${item.id}"')) {
        resumeIndex = lastIdx;
      }
    }

    final hiddenPrompt = _buildContinuationPrompt([
      (item: item, output: cleanOutput),
    ]);

    _setWaitingFirstToken(true);
    _setTyping(true);

    final stream = (item.runId != null && item.awaitsResult)
        ? _aiService.streamToolResult(
            runId: item.runId!,
            callId: item.callId ?? '',
            result: {'ok': true, 'output': cleanOutput},
            userId: userId,
          )
        : _aiService.streamResponse(
            hiddenPrompt,
            userId,
            chat.id,
            think: _settingsService.thinkingModeEnabled,
            autoExecute: _settingsService.autoExecuteActions,
            supportsToolResult: _settingsService.autoExecuteActions,
            history: _buildClientHistory(chat),
          );

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: item.title,
      existingMsgIndex: resumeIndex,
    );
  }

  Future<void> editAndResendMessage(
    ChatMessage userMessage,
    String newText,
    AppLocalizations l10n,
  ) async {
    final trimmed = newText.trim();
    if (_isTyping || !userMessage.isUserMessage || trimmed.isEmpty) return;

    final chat = _sessionService.currentChat;
    final userId = _sessionService.authService.userId;
    if (chat == null || userId == null) return;

    final idx = chat.messages.indexOf(userMessage);
    if (idx == -1) return;

    int turnsToPop = 0;
    for (int i = idx + 1; i < chat.messages.length; i++) {
      final msg = chat.messages[i];
      if (!msg.isUserMessage && msg.type == MessageType.text) {
        turnsToPop += _extractBackendTurns(msg.text);
      }
    }

    chat.messages.removeRange(idx, chat.messages.length);
    await chat.save();
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _sessionService.notifyListeners();

    if (turnsToPop > 0) {
      await _aiService.popLastTurn(userId, chat.id, count: turnsToPop);
    }

    await handleSendMessage(trimmed, l10n);
  }

  Future<void> regenerateMessage(
    ChatMessage targetBotMessage,
    AppLocalizations l10n,
  ) async {
    if (_isTyping || targetBotMessage.isUserMessage) return;

    final chat = _sessionService.currentChat;
    final userId = _sessionService.authService.userId;
    if (chat == null || userId == null) return;

    final targetIdx = chat.messages.indexOf(targetBotMessage);
    if (targetIdx == -1) return;

    ChatMessage? prevUserMsg;
    for (int i = targetIdx - 1; i >= 0; i--) {
      if (chat.messages[i].isUserMessage) {
        prevUserMsg = chat.messages[i];
        break;
      }
    }
    if (prevUserMsg == null) return;

    int removeEndIdx = targetIdx;
    while (removeEndIdx + 1 < chat.messages.length &&
        !chat.messages[removeEndIdx + 1].isUserMessage &&
        (chat.messages[removeEndIdx + 1].type == MessageType.file ||
            chat.messages[removeEndIdx + 1].type == MessageType.image)) {
      removeEndIdx++;
    }

    final isLatestTurn = removeEndIdx == chat.messages.length - 1;
    final turnsToPop = _extractBackendTurns(targetBotMessage.text);

    chat.messages.removeRange(targetIdx, removeEndIdx + 1);
    await chat.save();
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    _sessionService.notifyListeners();

    _setWaitingFirstToken(true);
    _setTyping(true);

    if (isLatestTurn) {
      await _aiService.popLastTurn(userId, chat.id, count: turnsToPop);
    }

    Stream<AgentEvent> stream;
    String? originalPrompt = prevUserMsg.text;

    if (prevUserMsg.type == MessageType.image &&
        prevUserMsg.imagePath != null &&
        prevUserMsg.imagePath!.isNotEmpty) {
      stream = _aiService.streamVisionResponse(
        imagePath: prevUserMsg.imagePath!,
        prompt: prevUserMsg.text,
        userId: userId,
        chatId: chat.id,
        think: _settingsService.thinkingModeEnabled,
        autoExecute: _settingsService.autoExecuteActions,
        history: _buildClientHistory(chat),
      );
    } else if (prevUserMsg.type == MessageType.file &&
        !kIsWeb &&
        prevUserMsg.fileUrl != null &&
        prevUserMsg.fileUrl!.isNotEmpty &&
        !(prevUserMsg.fileName ?? '').toLowerCase().endsWith('.zip')) {
      stream = _aiService.streamFileResponse(
        filePath: prevUserMsg.fileUrl,
        fileName: prevUserMsg.fileName ?? 'document.txt',
        prompt: prevUserMsg.text,
        userId: userId,
        chatId: chat.id,
        think: _settingsService.thinkingModeEnabled,
        autoExecute: _settingsService.autoExecuteActions,
        history: _buildClientHistory(chat),
      );
      originalPrompt = prevUserMsg.text.isNotEmpty
          ? prevUserMsg.text
          : prevUserMsg.fileName;
    } else {
      final promptText = prevUserMsg.text.trim().isNotEmpty
          ? prevUserMsg.text
          : (prevUserMsg.fileName ?? '');
      if (promptText.isEmpty) {
        _setWaitingFirstToken(false);
        _setTyping(false);
        return;
      }
      stream = _aiService.streamResponse(
        promptText,
        userId,
        chat.id,
        think: _settingsService.thinkingModeEnabled,
        autoExecute: _settingsService.autoExecuteActions,
        supportsToolResult: _settingsService.autoExecuteActions,
        history: _buildClientHistory(chat),
      );
      originalPrompt = promptText;
    }

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: originalPrompt,
    );
  }

  Future<void> stopGeneration() async {
    final cancelFn = _cancelActiveStream;
    _cancelActiveStream = null;
    if (cancelFn != null) {
      await cancelFn();
    } else {
      await _activeStreamSub?.cancel();
      _activeStreamSub = null;
      _setTranscriptionStatus(null);
      _setWaitingFirstToken(false);
      _setTyping(false);
    }
  }

  Future<void> _maybeShowInterstitialAd() async {
    if (!_isMobile) return;

    if (_random.nextInt(100) >= 14) {
      return;
    }
    if (_interstitialAdUnitId.isEmpty ||
        _interstitialAdUnitId == 'URL_NOT_FOUND') {
      debugPrint('[ADS] Interstitial Ad Unit ID is missing config.');
      return;
    }

    try {
      _interstitialAdLoader ??= InterstitialAdLoader();
      final ad = await _interstitialAdLoader!.loadAd(
        adRequest: AdRequest(adUnitId: _interstitialAdUnitId),
      );
      await ad.show();
    } on AdRequestError catch (error) {
      debugPrint('[ADS] Failed: ${error.description}');
    } catch (e) {
      debugPrint('[ADS] Error loading interstitial: $e');
    }
  }

  void _startTypingTimer() {
    _typingStopwatch.reset();
    _typingStopwatch.start();
    _stopwatchTimer?.cancel();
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

  void _setWaitingFirstToken(bool waiting) {
    if (_isWaitingFirstToken == waiting) return;
    _isWaitingFirstToken = waiting;
    notifyListeners();
  }

  void _setTranscriptionStatus(String? status) {
    if (_transcriptionStatus == status) return;
    _transcriptionStatus = status;
    notifyListeners();
  }

  Future<void> _runAiStream({
    required ChatSession chat,
    required AppLocalizations l10n,
    required Stream<AgentEvent> stream,
    String? originalPrompt,
    int? existingMsgIndex,
  }) async {
    final isVoiceReply = _settingsService.responseMode == ResponseMode.voice;
    final runStopwatch = Stopwatch()..start();
    int baseElapsedMs = 0;
    int backendTurns = 1;

    final thinkingBuffer = StringBuffer();
    final contentBuffer = StringBuffer();
    final toolSteps = <Map<String, dynamic>>[];
    final clientActions = <ClientActionItem>[];
    final generatedFiles = <FileGeneratedEvent>[];
    final localResultMedia = <ClientActionResult>[];
    int? assistantMsgIndex = existingMsgIndex;

    if (assistantMsgIndex != null &&
        assistantMsgIndex >= 0 &&
        assistantMsgIndex < chat.messages.length) {
      final existing = _parseExistingBubbleState(
        chat.messages[assistantMsgIndex].text,
      );
      baseElapsedMs = existing.elapsedMs;
      backendTurns = existing.backendTurns + 1;
      if (existing.thinking.isNotEmpty) {
        thinkingBuffer.write(existing.thinking);
      }
      toolSteps.addAll(existing.toolSteps);
      clientActions.addAll(existing.clientActions);
    }

    DateTime lastUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);
    bool wasCancelled = false;
    Stream<AgentEvent> currentStream = stream;
    int currentDepth = 0;

    String composeMessageText({bool isDone = false}) {
      final buffer = StringBuffer();
      final thinking = thinkingBuffer.toString();
      final content = contentBuffer.toString();
      final elapsedMs = baseElapsedMs + runStopwatch.elapsedMilliseconds;

      if (elapsedMs > 0) {
        buffer.write('<gen_ms>$elapsedMs</gen_ms>');
      }
      if (backendTurns > 1) {
        buffer.write('<turns>$backendTurns</turns>');
      }

      if (thinking.isNotEmpty) {
        if (content.isNotEmpty ||
            toolSteps.isNotEmpty ||
            clientActions.isNotEmpty ||
            isDone) {
          buffer.write('<think>$thinking</think>');
        } else {
          buffer.write('<think>$thinking');
        }
      }

      if (toolSteps.isNotEmpty) {
        final serializedSteps = isDone
            ? toolSteps
                .map((s) => {
                      ...s,
                      if (s['status'] == 'running') 'status': 'done',
                    })
                .toList()
            : toolSteps;
        buffer
            .write('<agent_steps>${json.encode(serializedSteps)}</agent_steps>');
      }

      if (clientActions.isNotEmpty) {
        buffer.write(
          '<client_actions>${json.encode(clientActions.map((a) => a.toJson()).toList())}</client_actions>',
        );
      }

      if (content.isNotEmpty) {
        if (buffer.isNotEmpty) buffer.write('\n');
        buffer.write(content);
      }

      return buffer.toString();
    }

    void updateStreamingBubble({bool isDone = false}) {
      final currentText = composeMessageText(isDone: isDone);
      final updatedMessage = ChatMessage(
        type: MessageType.text,
        text: currentText,
        isUserMessage: false,
        timestamp: DateTime.now(),
      );

      if (assistantMsgIndex == null) {
        chat.messages.add(updatedMessage);
        assistantMsgIndex = chat.messages.length - 1;
      } else {
        chat.messages[assistantMsgIndex!] = updatedMessage;
      }
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      _sessionService.notifyListeners();
    }

    try {
      while (!wasCancelled) {
        final completer = Completer<void>();
        final stepNewActionsIndices = <int>[];
        String? stepErrorMessage;
        bool stepHadContent = false;
        AwaitingToolResultEvent? pendingToolRun;

        _cancelActiveStream = () async {
          wasCancelled = true;
          runStopwatch.stop();
          await _activeStreamSub?.cancel();
          _activeStreamSub = null;
          if (thinkingBuffer.isNotEmpty ||
              toolSteps.isNotEmpty ||
              clientActions.isNotEmpty ||
              contentBuffer.isNotEmpty) {
            updateStreamingBubble(isDone: true);
            await chat.save();
          }
          if (!completer.isCompleted) completer.complete();
        };

        _activeStreamSub = currentStream.listen(
          (event) {
            var forceImmediateUi = false;

            switch (event) {
              case ThinkingEvent(:final text):
                if (currentDepth > 0 &&
                    thinkingBuffer.isNotEmpty &&
                    !stepHadContent) {
                  thinkingBuffer.write('\n\n');
                }
                thinkingBuffer.write(text);
              case TextDeltaEvent(:final text):
                stepHadContent = true;
                contentBuffer.write(text);
              case ToolStartEvent(:final id, :final name, :final label):
                toolSteps.add({
                  'id': id,
                  'name': name,
                  'label': label,
                  'summary': '',
                  'status': 'running',
                });
                forceImmediateUi = true;
                if (isVoiceReply) {
                  _setTranscriptionStatus('$label...');
                }
              case ToolEndEvent(
                  :final id,
                  :final name,
                  :final label,
                  :final summary,
                  :final ok,
                ):
                final idx = toolSteps.indexWhere((s) => s['id'] == id);
                final entry = {
                  'id': id,
                  'name': name,
                  'label': label,
                  'summary': summary,
                  'status': ok ? 'done' : 'error',
                };
                if (idx != -1) {
                  toolSteps[idx] = entry;
                } else {
                  toolSteps.add(entry);
                }
                forceImmediateUi = true;
              case ClientActionEvent():
                clientActions.add(event.toItem());
                stepNewActionsIndices.add(clientActions.length - 1);
                forceImmediateUi = true;
              case AwaitingToolResultEvent():
                pendingToolRun = event;
              case FileGeneratedEvent():
                generatedFiles.add(event);
            }

            if (isVoiceReply) return;

            if (_isWaitingFirstToken) {
              _setWaitingFirstToken(false);
            }
            final now = DateTime.now();
            if (forceImmediateUi ||
                assistantMsgIndex == null ||
                now.difference(lastUiUpdate).inMilliseconds >= 120) {
              lastUiUpdate = now;
              updateStreamingBubble();
            }
          },
          onError: (Object error) async {
            debugPrint('Stream error: $error');
            stepErrorMessage =
                error is ApiException ? error.message : l10n.errorAINetwork;
            if (!completer.isCompleted) completer.complete();
          },
          onDone: () {
            if (!completer.isCompleted) completer.complete();
          },
          cancelOnError: true,
        );

        await completer.future;
        _activeStreamSub = null;

        if (wasCancelled) break;

        if (stepErrorMessage != null) {
          runStopwatch.stop();
          if (thinkingBuffer.isEmpty &&
              toolSteps.isEmpty &&
              clientActions.isEmpty &&
              contentBuffer.isEmpty) {
            await _addErrorMessage(stepErrorMessage!);
          } else {
            if (contentBuffer.isEmpty) {
              contentBuffer.write(stepErrorMessage);
            }
            updateStreamingBubble(isDone: true);
            await chat.save();
          }
          break;
        }

        final autoFollowups = <({ClientActionItem item, String output})>[];
        if (stepNewActionsIndices.isNotEmpty &&
            currentDepth < _maxAutoFollowupDepth) {
          for (final actionIdx in stepNewActionsIndices) {
            if (wasCancelled) break;
            final item = clientActions[actionIdx];
            if (item.status != 'pending') continue;
            final isAutoReminder = item.action == 'create_reminder';
            if (!isAutoReminder && !_settingsService.autoExecuteActions) {
              continue;
            }
            if (_requiresManualApproval(item)) continue;

            _setTranscriptionStatus('Выполняю: ${item.title}...');
            final resolved = resolveClientAction(item);
            final result = await ClientToolRegistry.execute(resolved);
            if (wasCancelled) break;

            if (result.ok && result.resultPath != null) {
              localResultMedia.add(result);
            }

            final updated = item.copyWith(
              status: result.ok ? 'executed' : 'error',
              resultMessage: result.message,
              output: result.output,
            );
            clientActions[actionIdx] = updated;
            updateStreamingBubble(isDone: false);
            await chat.save();

            final out = result.output?.trim();
            if (out != null && out.isNotEmpty) {
              autoFollowups.add((item: updated, output: out));
            }
          }
          _setTranscriptionStatus(null);
        }

        if (wasCancelled) break;

        if (autoFollowups.isNotEmpty && currentDepth < _maxAutoFollowupDepth) {
          final userId = _sessionService.authService.userId;
          if (userId != null) {
            contentBuffer.clear();
            updateStreamingBubble(isDone: false);
            _setWaitingFirstToken(true);
            currentDepth++;
            if (pendingToolRun != null) {
              final first = autoFollowups.first;
              currentStream = _aiService.streamToolResult(
                runId: pendingToolRun!.runId,
                callId: pendingToolRun!.callId,
                result: {
                  'ok': first.item.status == 'executed',
                  'message': first.item.resultMessage ?? '',
                  'output': first.output,
                },
                userId: userId,
              );
            } else {
              backendTurns++;
              final continuationPrompt =
                  _buildContinuationPrompt(autoFollowups);
              currentStream = _aiService.streamResponse(
                continuationPrompt,
                userId,
                chat.id,
                think: _settingsService.thinkingModeEnabled,
                autoExecute: _settingsService.autoExecuteActions,
                supportsToolResult: _settingsService.autoExecuteActions,
                history: _buildClientHistory(chat),
              );
            }
            continue;
          }
        }

        runStopwatch.stop();
        final fullContent = contentBuffer.toString();
        final hasAnything = fullContent.trim().isNotEmpty ||
            thinkingBuffer.isNotEmpty ||
            toolSteps.isNotEmpty ||
            clientActions.isNotEmpty;

        if (!hasAnything && generatedFiles.isEmpty && localResultMedia.isEmpty) {
          if (assistantMsgIndex == null) {
            await _addErrorMessage(l10n.errorAINetwork);
          }
        } else if (fullContent.startsWith('IMAGE_URL::') ||
            fullContent.startsWith('FILE_URL::')) {
          if (assistantMsgIndex != null) {
            chat.messages.removeAt(assistantMsgIndex!);
          }
          await _processAiResponse(fullContent, chat, l10n,
              originalPrompt: originalPrompt);
        } else if (isVoiceReply &&
            fullContent.trim().isNotEmpty &&
            clientActions.isEmpty) {
          if (assistantMsgIndex != null) {
            chat.messages.removeAt(assistantMsgIndex!);
          }
          _setTranscriptionStatus('Озвучиваю ответ...');
          try {
            await _processTextResponse(
              fullContent,
              chat,
              l10n,
              displayText: composeMessageText(isDone: true),
            );
          } finally {
            _setTranscriptionStatus(null);
          }
        } else if (hasAnything) {
          updateStreamingBubble(isDone: true);
          await chat.save();
        }

        for (final media in localResultMedia) {
          await _attachActionResultMedia(media, l10n);
        }

        for (final fileEvent in generatedFiles) {
          await _addMessageToChat(
            ChatMessage(
              type: MessageType.file,
              text: '',
              isUserMessage: false,
              timestamp: DateTime.now(),
              fileName: fileEvent.fileName,
              fileUrl: fileEvent.fileUrl,
            ),
            l10n,
          );
        }
        break;
      }
    } catch (e) {
      runStopwatch.stop();
      debugPrint('Error in _runAiStream: $e');
      final errorMessage = e is ApiException ? e.message : l10n.errorAINetwork;
      await _addErrorMessage(errorMessage);
    } finally {
      runStopwatch.stop();
      _cancelActiveStream = null;
      _activeStreamSub = null;
      _setTranscriptionStatus(null);
      _setWaitingFirstToken(false);
      _setTyping(false);
    }
  }

  Future<void> handleSendMessage(String text, AppLocalizations l10n) async {
    if (text.trim().isEmpty || _isTyping) {
      return;
    }

    final chat = await _ensureActiveChat(l10n);
    if (chat == null) return;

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

    _setWaitingFirstToken(true);
    _setTyping(true);

    final userId = _sessionService.authService.userId;
    if (userId == null) {
      await _addErrorMessage(l10n.errorAINetwork);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    }

    final stream = _aiService.streamResponse(
      text,
      userId,
      chat.id,
      think: _settingsService.thinkingModeEnabled,
      autoExecute: _settingsService.autoExecuteActions,
      supportsToolResult: _settingsService.autoExecuteActions,
      history: _buildClientHistory(chat),
    );

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: text,
    );
  }

  Future<void> sendFileMessage(
    String? filePath,
    Uint8List? fileBytes,
    String fileName,
    String? prompt,
    AppLocalizations l10n,
  ) async {
    if (_isTyping) return;

    final chat = await _ensureActiveChat(l10n);
    if (chat == null) return;

    final persistedFilePath = kIsWeb
        ? filePath
        : (await savePickedFile(filePath, fileName, bytes: fileBytes) ??
            filePath);

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.file,
        text: prompt ?? '',
        fileName: fileName,
        fileUrl: persistedFilePath,
        isUserMessage: true,
        timestamp: DateTime.now(),
      ),
      l10n,
    );

    await _maybeShowInterstitialAd();

    _setWaitingFirstToken(true);
    _setTyping(true);

    final userId = _sessionService.authService.userId;
    if (userId == null) {
      await _addErrorMessage(l10n.errorAINetwork);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    }

    final isZip = fileName.toLowerCase().endsWith('.zip');
    final Stream<AgentEvent> stream;
    if (isZip) {
      final userText = (prompt != null && prompt.trim().isNotEmpty)
          ? prompt.trim()
          : 'Покажи содержимое этого архива';
      stream = _aiService.streamResponse(
        'Пользователь прикрепил локальный ZIP-архив `$fileName` (source_path="last_file").\n'
        'Запрос: $userText\n'
        'Используй инструмент `manage_archive`.',
        userId,
        chat.id,
        think: _settingsService.thinkingModeEnabled,
        autoExecute: _settingsService.autoExecuteActions,
        history: _buildClientHistory(chat),
      );
    } else {
      stream = _aiService.streamFileResponse(
        filePath: persistedFilePath,
        fileBytes: fileBytes,
        fileName: fileName,
        prompt: prompt,
        userId: userId,
        chatId: chat.id,
        think: _settingsService.thinkingModeEnabled,
        autoExecute: _settingsService.autoExecuteActions,
        history: _buildClientHistory(chat),
      );
    }

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: (prompt != null && prompt.isNotEmpty) ? prompt : fileName,
    );
  }

  Future<void> sendImageMessage(
    String imagePath,
    Uint8List? imageBytes,
    String? prompt,
    AppLocalizations l10n,
  ) async {
    if (_isTyping) return;

    final chat = await _ensureActiveChat(l10n);
    if (chat == null) return;

    final savedImagePath = await _saveImageLocally(imagePath, bytes: imageBytes);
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

    _setWaitingFirstToken(true);
    _setTyping(true);

    final userId = _sessionService.authService.userId;
    if (userId == null) {
      await _addErrorMessage(l10n.errorImageResponse);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    }

    final stream = _aiService.streamVisionResponse(
      imagePath: effectivePath,
      imageBytes: imageBytes,
      prompt: prompt,
      userId: userId,
      chatId: chat.id,
      think: _settingsService.thinkingModeEnabled,
      autoExecute: _settingsService.autoExecuteActions,
      history: _buildClientHistory(chat),
    );

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: prompt,
    );
  }

  Future<void> sendVoiceMessage(String path, AppLocalizations l10n) async {
    if (_isTyping) {
      await _deleteLocalFile(path);
      return;
    }

    final chat = await _ensureActiveChat(l10n);
    final userId = _sessionService.authService.userId;
    if (chat == null || userId == null) {
      await _deleteLocalFile(path);
      return;
    }

    _setTranscriptionStatus(l10n.statusProcessingVoice);
    _setWaitingFirstToken(true);
    _setTyping(true);

    Map<String, String?>? response;
    try {
      response = await _sttService.getTranscriptionAndResponse(
        path,
        userId,
        chatId: chat.id,
        think: _settingsService.thinkingModeEnabled,
        onlyTranscribe: true,
      );
    } catch (e) {
      debugPrint('Voice STT error: $e');
      await _addErrorMessage(l10n.errorHandleVoice);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    } finally {
      await _deleteLocalFile(path);
      _setTranscriptionStatus(null);
    }

    if (response == null) {
      await _addErrorMessage(l10n.errorVoiceRecognition);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    }

    final transcription = (response['transcription'] ?? '').trim();
    if (transcription.isEmpty) {
      await _addErrorMessage(l10n.errorVoiceRecognition);
      _setWaitingFirstToken(false);
      _setTyping(false);
      return;
    }

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.text,
        text: transcription,
        isUserMessage: true,
        timestamp: DateTime.now(),
      ),
      l10n,
    );

    final aiResponse = response['output'];
    final imageUrl = response['imageUrl'];
    final fileUrl = response['fileUrl'];
    final fileName = response['fileName'];

    if ((imageUrl != null && imageUrl.isNotEmpty) ||
        (fileUrl != null &&
            fileUrl.isNotEmpty &&
            fileName != null &&
            fileName.isNotEmpty) ||
        (aiResponse != null && aiResponse.isNotEmpty)) {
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
        }
      } catch (e) {
        await _addErrorMessage(l10n.errorUnknown);
      } finally {
        _setWaitingFirstToken(false);
        if (!requiresTTS) {
          _setTyping(false);
        } else {
          Future.delayed(
              const Duration(milliseconds: 200), () => _setTyping(false));
        }
        await _maybeShowInterstitialAd();
      }
      return;
    }

    await _maybeShowInterstitialAd();

    final stream = _aiService.streamResponse(
      transcription,
      userId,
      chat.id,
      think: _settingsService.thinkingModeEnabled,
      autoExecute: _settingsService.autoExecuteActions,
      supportsToolResult: _settingsService.autoExecuteActions,
      history: _buildClientHistory(chat),
    );

    await _runAiStream(
      chat: chat,
      l10n: l10n,
      stream: stream,
      originalPrompt: transcription,
    );
  }

  Future<bool> _processTextResponse(
    String aiResponseMarkdown,
    ChatSession chat,
    AppLocalizations l10n, {
    String? displayText,
  }) async {
    if (aiResponseMarkdown.trim().isEmpty) return false;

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

    String finalText = displayText ?? aiResponseMarkdown;
    if (ttsFailed && !kIsWeb) {
      finalText += l10n.errorTTS;
    }

    await _addMessageToChat(
      ChatMessage(
        type: MessageType.text,
        text: finalText,
        isUserMessage: false,
        timestamp: DateTime.now(),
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
        message.isUserMessage) {
      String? titleSource;
      if (message.type == MessageType.text &&
          message.text.isNotEmpty &&
          !_isImageGenerationRequest(message.text)) {
        titleSource = message.text;
      } else if (message.type == MessageType.file) {
        titleSource = message.text.trim().isNotEmpty
            ? message.text.trim()
            : message.fileName;
      } else if (message.type == MessageType.image &&
          message.text.trim().isNotEmpty) {
        titleSource = message.text.trim();
      }
      if (titleSource != null && titleSource.isNotEmpty) {
        final newTitle = titleSource.length > 30
            ? '${titleSource.substring(0, 27)}...'
            : titleSource;
        await _sessionService.renameChat(chat.id, newTitle);
      }
    }
    chat.messages.add(message);

    await chat.save();

    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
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
      // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
      _sessionService.notifyListeners();
    }
  }

  Future<String?> _saveAudioFile(Uint8List audioData) async {
    return await saveAudioBytes(audioData);
  }

  Future<String?> _saveImageLocally(String imagePath, {Uint8List? bytes}) async {
    return await saveImageFile(imagePath, bytes: bytes);
  }

  Future<void> _deleteLocalFile(String path) async {
    await deleteLocalFile(path);
  }

  @override
  void dispose() {
    _cancelActiveStream = null;
    _activeStreamSub?.cancel();
    _stopwatchTimer?.cancel();
    typingDurationNotifier.dispose();
    _interstitialAdLoader?.cancelLoading();
    super.dispose();
  }
}