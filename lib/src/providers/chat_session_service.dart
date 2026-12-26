import 'package:material_ui/material_ui.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:uuid/uuid.dart';
import '../data/services/auth_service.dart';
import '../models/chat_session.dart';
import '../models/chat_message.dart';

class ChatSessionService extends ChangeNotifier {
  final AuthService authService;

  LazyBox<ChatSession>? _chatBox;

  List<ChatSession> _chatSessions = [];
  String? _selectedChatId;
  bool _isLoading = true;
  bool _mounted = true;

  List<ChatSession> get chatSessions => _chatSessions;
  String? get selectedChatId => _selectedChatId;
  bool get isLoading => _isLoading;

  ChatSession? get currentChat {
    if (_selectedChatId == null || _chatSessions.isEmpty) return null;
    try {
      return _chatSessions.firstWhere((c) => c.id == _selectedChatId);
    } catch (e) {
      return null;
    }
  }

  ChatSessionService(this.authService) {
    authService.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  void _onAuthChanged() async {
    if (!_isLoading) {
      _isLoading = true;
      if (_mounted) notifyListeners();
    }

    final userId = authService.userId;
    if (_chatBox != null && _chatBox!.name != 'chatSessionsBox_$userId') {
      await _chatBox?.close();
      _chatBox = null;
      _chatSessions = [];
      _selectedChatId = null;
    }

    try {
      if (userId != null && (_chatBox == null || !_chatBox!.isOpen)) {
        _chatBox =
            await Hive.openLazyBox<ChatSession>('chatSessionsBox_$userId');
        debugPrint("🟢 Hive LazyBox Opened: ${_chatBox!.name}");

        await _loadChats();
      } else if (userId == null) {
        _chatSessions = [];
        _selectedChatId = null;
      }
    } catch (e) {
      debugPrint("🔴 FATAL HIVE ERROR: $e");
      if (userId != null) {
        await Hive.deleteBoxFromDisk('chatSessionsBox_$userId');
        debugPrint("⚠️ Corrupted Box Deleted. Creating fresh...");
        _chatBox =
            await Hive.openLazyBox<ChatSession>('chatSessionsBox_$userId');
        await _loadChats();
      }
    } finally {
      _isLoading = false;
      if (_mounted) notifyListeners();
    }
  }

  Future<void> _loadChats() async {
    if (_chatBox == null || !_chatBox!.isOpen) return;

    try {
      final keys = _chatBox!.keys;

      final futures = keys.map((key) => _chatBox!.get(key));
      final results = await Future.wait(futures);

      _chatSessions = results.whereType<ChatSession>().toList();

      debugPrint("🟢 Loaded ${_chatSessions.length} chats from LazyBox");
    } catch (e) {
      debugPrint("🔴 Error reading chats from Hive LazyBox: $e");
      _chatSessions = [];
      await _chatBox!.clear();
    }

    _sortSessions();

    if (_selectedChatId == null ||
        !_chatSessions.any((c) => c.id == _selectedChatId)) {
      if (_chatSessions.isNotEmpty) {
        _selectedChatId = _chatSessions.first.id;
      } else {
        _selectedChatId = null;
      }
    }

    if (_mounted) notifyListeners();
  }

  void _sortSessions() {
    _chatSessions.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      final aTime =
          a.messages.isNotEmpty ? a.messages.last.timestamp : DateTime(1970);
      final bTime =
          b.messages.isNotEmpty ? b.messages.last.timestamp : DateTime(1970);
      return bTime.compareTo(aTime);
    });
  }

  Future<void> createNewChat(String defaultTitle) async {
    if (_chatBox == null || !_chatBox!.isOpen) return;

    final newChat = ChatSession(id: const Uuid().v4(), title: defaultTitle);

    await _chatBox!.put(newChat.id, newChat);

    final pinnedCount = _chatSessions.where((c) => c.isPinned).length;
    _chatSessions.insert(pinnedCount, newChat);

    selectChat(newChat.id);
  }

  void selectChat(String id) {
    if (_selectedChatId != id) {
      _selectedChatId = id;
      if (_mounted) notifyListeners();
    }
  }

  Future<void> deleteChat(String id) async {
    if (_chatBox == null) return;

    await _chatBox!.delete(id);

    _chatSessions.removeWhere((c) => c.id == id);

    if (_selectedChatId == id) {
      _selectedChatId = null;
      if (_chatSessions.isNotEmpty) {
        _selectedChatId = _chatSessions.first.id;
      }
    }
    if (_mounted) notifyListeners();
  }

  Future<void> renameChat(String id, String newTitle) async {
    final chat = _chatSessions.firstWhere((c) => c.id == id,
        orElse: () => ChatSession(id: 'err'));
    if (chat.id != 'err') {
      chat.title = newTitle;
      await chat.save();
      if (_mounted) notifyListeners();
    }
  }

  Future<void> pinUnpinChat(String id) async {
    final chat = _chatSessions.firstWhere((c) => c.id == id,
        orElse: () => ChatSession(id: 'err'));
    if (chat.id != 'err') {
      chat.isPinned = !chat.isPinned;
      await chat.save();
      _sortSessions();
      if (_mounted) notifyListeners();
    }
  }

  Future<void> deleteMessage(String chatId, ChatMessage message) async {
    final chat = _chatSessions.firstWhere((c) => c.id == chatId,
        orElse: () => ChatSession(id: 'err'));
    if (chat.id != 'err') {
      chat.messages.remove(message);
      await chat.save();
      if (_mounted) notifyListeners();
    }
  }

  @override
  void dispose() {
    _mounted = false;
    authService.removeListener(_onAuthChanged);
    super.dispose();
  }
}
