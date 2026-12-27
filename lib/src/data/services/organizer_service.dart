import 'dart:convert';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/data/services/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class ListSummary {
  final String name;
  final int total;
  final int active;

  const ListSummary({
    required this.name,
    required this.total,
    required this.active,
  });

  factory ListSummary.fromJson(Map<String, dynamic> json) {
    return ListSummary(
      name: (json['name'] ?? 'покупки').toString(),
      total: (json['total'] as num?)?.toInt() ?? 0,
      active: (json['active'] as num?)?.toInt() ?? 0,
    );
  }
}

class SmartListItem {
  final int id;
  final String text;
  final bool done;

  const SmartListItem({
    required this.id,
    required this.text,
    required this.done,
  });

  SmartListItem copyWith({bool? done}) => SmartListItem(
        id: id,
        text: text,
        done: done ?? this.done,
      );

  factory SmartListItem.fromJson(Map<String, dynamic> json) {
    return SmartListItem(
      id: (json['id'] as num).toInt(),
      text: (json['text'] ?? '').toString(),
      done: json['done'] == true,
    );
  }
}

class ExpenseCategoryTotal {
  final String category;
  final double total;
  final int count;

  const ExpenseCategoryTotal({
    required this.category,
    required this.total,
    required this.count,
  });

  factory ExpenseCategoryTotal.fromJson(Map<String, dynamic> json) {
    return ExpenseCategoryTotal(
      category: (json['category'] ?? 'разное').toString(),
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class ExpenseEntry {
  final int id;
  final double amount;
  final String category;
  final String? note;
  final DateTime? spentAt;

  const ExpenseEntry({
    required this.id,
    required this.amount,
    required this.category,
    this.note,
    this.spentAt,
  });

  factory ExpenseEntry.fromJson(Map<String, dynamic> json) {
    final rawDate = (json['spent_at'] ?? '').toString();
    return ExpenseEntry(
      id: (json['id'] as num).toInt(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      category: (json['category'] ?? 'разное').toString(),
      note: json['note']?.toString(),
      spentAt: rawDate.isNotEmpty ? DateTime.tryParse(rawDate)?.toLocal() : null,
    );
  }
}

class ExpensesOverview {
  final int periodDays;
  final double totalRub;
  final List<ExpenseCategoryTotal> byCategory;
  final List<ExpenseEntry> recent;

  const ExpensesOverview({
    required this.periodDays,
    required this.totalRub,
    required this.byCategory,
    required this.recent,
  });

  factory ExpensesOverview.fromJson(Map<String, dynamic> json) {
    final cats = (json['by_category'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ExpenseCategoryTotal.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final rec = (json['recent'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ExpenseEntry.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    return ExpensesOverview(
      periodDays: (json['period_days'] as num?)?.toInt() ?? 30,
      totalRub: (json['total_rub'] as num?)?.toDouble() ?? 0.0,
      byCategory: cats,
      recent: rec,
    );
  }
}

class ReminderItem {
  final int id;
  final String text;
  final DateTime? nextOccurrenceLocal;
  final bool isRecurring;
  final String? recurrenceRule;

  const ReminderItem({
    required this.id,
    required this.text,
    this.nextOccurrenceLocal,
    this.isRecurring = false,
    this.recurrenceRule,
  });

  factory ReminderItem.fromJson(Map<String, dynamic> json) {
    final raw = (json['next_occurrence'] ?? '').toString().trim();
    DateTime? parsed;
    if (raw.isNotEmpty) {
      // Backend returns UTC ISO (with or without Z)
      final withZone =
          raw.endsWith('Z') || raw.contains('+') ? raw : '${raw}Z';
      parsed = DateTime.tryParse(withZone)?.toLocal();
    }
    return ReminderItem(
      id: (json['id'] as num).toInt(),
      text: (json['text'] ?? '').toString(),
      nextOccurrenceLocal: parsed,
      isRecurring: json['is_recurring'] == true,
      recurrenceRule: json['recurrence_rule']?.toString(),
    );
  }
}

class OrganizerService {
  static final OrganizerService _instance = OrganizerService._internal();
  factory OrganizerService() => _instance;
  OrganizerService._internal();

  static const Duration _timeout = Duration(seconds: 15);

  Future<Map<String, String>> _headers({
    bool jsonBody = false,
    bool forceRefresh = false,
  }) async {
    final auth =
        await AuthService.ensureAuthorizationHeader(forceRefresh: forceRefresh);
    return {
      if (jsonBody) 'Content-Type': 'application/json',
      'Authorization': ?auth,
    };
  }

  Future<http.Response> _withAuthRetry(
    Uri primaryUri,
    Future<http.Response> Function(Uri uri, Map<String, String> headers) run, {
    bool jsonBody = false,
  }) async {
    Future<http.Response> exec(Map<String, String> headers) {
      return ApiEndpointManager.instance.runHttp(
        (uri) => run(uri, headers),
        primaryUri,
        primaryTimeout: _timeout,
        fallbackTimeout: _timeout,
      );
    }

    var resp = await exec(await _headers(jsonBody: jsonBody));
    if (resp.statusCode == 401) {
      resp = await exec(await _headers(jsonBody: jsonBody, forceRefresh: true));
    }
    return resp;
  }

  String _errorDetail(http.Response resp, String fallbackLabel) {
    try {
      final decoded = json.decode(resp.body);
      if (decoded is Map && decoded['detail'] != null) {
        final detail = decoded['detail'].toString().trim();
        if (detail.isNotEmpty) return detail;
      }
    } catch (_) {}
    return '$fallbackLabel (${resp.statusCode})';
  }

  // -------------------- Lists --------------------

  Future<List<ListSummary>> fetchListNames() async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.listsAllUrl),
      (uri, h) => http.get(uri, headers: h),
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Ошибка загрузки списков'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['lists'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ListSummary.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<SmartListItem>> fetchListItems(String listName) async {
    final uri = Uri.parse(AppConfig.listsUrl)
        .replace(queryParameters: {'list_name': listName});
    final resp = await _withAuthRetry(uri, (u, h) => http.get(u, headers: h));
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Ошибка загрузки списка'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SmartListItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<SmartListItem>> addListItems(
    String listName,
    List<String> items,
  ) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.listsUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'action': 'add',
          'list_name': listName,
          'items': items,
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось добавить'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SmartListItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<SmartListItem>> toggleListItem(
    String listName,
    int itemId,
  ) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.listsUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'action': 'toggle_id',
          'list_name': listName,
          'item_id': itemId,
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось обновить'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SmartListItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<SmartListItem>> removeListItem(
    String listName,
    int itemId,
  ) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.listsUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'action': 'remove_id',
          'list_name': listName,
          'item_id': itemId,
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось удалить'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SmartListItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<List<SmartListItem>> clearDoneItems(String listName) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.listsUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'action': 'clear_done',
          'list_name': listName,
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось очистить'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((m) => SmartListItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  // -------------------- Expenses --------------------

  Future<ExpensesOverview> fetchExpenses({int periodDays = 30}) async {
    final uri = Uri.parse(AppConfig.expensesUrl)
        .replace(queryParameters: {'period_days': periodDays.toString()});
    final resp = await _withAuthRetry(uri, (u, h) => http.get(u, headers: h));
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Ошибка загрузки расходов'));
    }
    return ExpensesOverview.fromJson(
      json.decode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<void> addExpense({
    required double amount,
    required String category,
    String? note,
  }) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.expensesUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'action': 'add',
          'amount': amount,
          'category': category,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось записать расход'));
    }
  }

  Future<void> deleteExpense(int expenseId) async {
    final resp = await _withAuthRetry(
      Uri.parse('${AppConfig.expensesUrl}/$expenseId'),
      (u, h) => http.delete(u, headers: h),
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось удалить расход'));
    }
  }

  // -------------------- Reminders --------------------

  Future<List<ReminderItem>> fetchReminders({bool syncLocal = true}) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.remindersUrl),
      (u, h) => http.get(u, headers: h),
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Ошибка загрузки напоминаний'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    final list = (data['reminders'] as List? ?? [])
        .whereType<Map>()
        .map((m) => ReminderItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    if (syncLocal) {
      try {
        await NotificationService().syncReminders(
          list
              .map((r) => (
                    id: r.id,
                    text: r.text,
                    whenLocal: r.nextOccurrenceLocal,
                    recurrence: r.recurrenceRule,
                  ))
              .toList(),
        );
      } catch (e) {
        debugPrint('⚠️ Reminder local sync warning: $e');
      }
    }
    return list;
  }

  Future<ReminderItem> createReminder({
    required String text,
    required DateTime whenLocal,
    String? recurrence,
  }) async {
    final resp = await _withAuthRetry(
      Uri.parse(AppConfig.remindersUrl),
      (u, h) => http.post(
        u,
        headers: h,
        body: json.encode({
          'text': text.trim(),
          'when_iso': whenLocal.toUtc().toIso8601String(),
          if (recurrence != null && recurrence.isNotEmpty)
            'recurrence': recurrence,
          'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
        }),
      ),
      jsonBody: true,
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось создать напоминание'));
    }
    final data = json.decode(resp.body) as Map<String, dynamic>;
    final item = ReminderItem.fromJson(
      Map<String, dynamic>.from(data['reminder'] as Map),
    );

    await NotificationService().scheduleReminder(
      id: item.id,
      text: item.text,
      whenLocal: item.nextOccurrenceLocal ?? whenLocal,
      recurrence: item.recurrenceRule,
    );
    return item;
  }

  Future<void> deleteReminder(int reminderId) async {
    final resp = await _withAuthRetry(
      Uri.parse('${AppConfig.remindersUrl}/$reminderId'),
      (u, h) => http.delete(u, headers: h),
    );
    if (resp.statusCode != 200) {
      throw Exception(_errorDetail(resp, 'Не удалось удалить напоминание'));
    }
    await NotificationService().cancelReminder(reminderId);
  }
}
