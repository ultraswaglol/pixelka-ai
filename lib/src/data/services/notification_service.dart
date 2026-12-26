import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const int _inactivityId = 0;
  static const int _reminderIdOffset = 100000;
  static const int _reminderIdMod = 1000000;
  static const String _reminderChannelId = 'pixelka_reminders_v1';
  static const MethodChannel _deviceChannel =
      MethodChannel('pixelka/device_actions');

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  bool get _isMobile =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  int reminderNotificationId(int backendId) {
    final normalized = backendId.abs() % _reminderIdMod;
    return _reminderIdOffset + normalized;
  }

  Future<void> init() async {
    if (!_isMobile) return;
    if (_initialized) return;

    tz.initializeTimeZones();
    await _configureLocalTimezone();

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/launcher_icon');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
      requestSoundPermission: true,
      requestBadgePermission: true,
      requestAlertPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsDarwin,
    );

    await flutterLocalNotificationsPlugin.initialize(
      settings: initializationSettings,
    );

    final androidPlugin = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.requestNotificationsPermission();
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _reminderChannelId,
          'Напоминания Пиксельки',
          description: 'Ваши запланированные напоминания',
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
    }

    _initialized = true;
  }

  Future<void> _configureLocalTimezone() async {
    if (!_isAndroid) return;
    try {
      final raw = await _deviceChannel.invokeMethod<dynamic>('get_timezone');
      final tzName = (raw is Map ? raw['timezone'] : raw)?.toString().trim();
      if (tzName != null && tzName.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(tzName));
        debugPrint('🌍 Notification timezone set to: $tzName');
      }
    } catch (e) {
      debugPrint('⚠️ Failed to set local timezone, using UTC fallback: $e');
    }
  }

  Future<bool> areNotificationsEnabled() async {
    if (!_isMobile) return false;
    await init();
    if (_isAndroid) {
      final androidPlugin = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      return (await androidPlugin?.areNotificationsEnabled()) ?? true;
    }
    return true;
  }

  Future<bool> requestPermissions() async {
    if (!_isMobile) return false;
    await init();
    if (_isAndroid) {
      final androidPlugin = flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      try {
        await androidPlugin?.requestExactAlarmsPermission();
      } catch (_) {}
      return granted ?? (await areNotificationsEnabled());
    }
    return true;
  }

  Future<void> scheduleInactivityNotification() async {
    if (!_isMobile) return;
    await init();

    // Отменяем ТОЛЬКО уведомление о неактивности (id=0), не трогаем напоминания пользователя!
    await flutterLocalNotificationsPlugin.cancel(id: _inactivityId);

    final scheduledDate =
        tz.TZDateTime.now(tz.local).add(const Duration(days: 5));

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'inactivity_channel_id',
      'Уведомления Пиксельки',
      channelDescription: 'Напоминания о возвращении в чат',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
    );

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: _inactivityId,
        title: 'Пикселька на связи',
        body: 'Если нужна помощь с делами, списком или советом — просто напишите.',
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('🔴 Ошибка планирования inactivity-уведомления: $e');
    }
  }

  DateTimeComponents? _matchComponentsForRecurrence(String? recurrence) {
    final rec = (recurrence ?? '').trim().toLowerCase();
    if (rec.isEmpty) return null;
    if (rec.contains('daily') ||
        rec.contains('ежеднев') ||
        rec.contains('каждый день')) {
      return DateTimeComponents.time;
    }
    if (rec.contains('weekly') ||
        rec.contains('еженед') ||
        rec.contains('каждую неделю') ||
        rec.contains('понедель') ||
        rec.contains('вторник') ||
        rec.contains('сред') ||
        rec.contains('четверг') ||
        rec.contains('пятниц') ||
        rec.contains('суббот') ||
        rec.contains('воскрес')) {
      return DateTimeComponents.dayOfWeekAndTime;
    }
    if (rec.contains('monthly') ||
        rec.contains('ежемесяч') ||
        rec.contains('каждый месяц') ||
        rec.contains('числ')) {
      return DateTimeComponents.dayOfMonthAndTime;
    }
    return null;
  }

  /// Планирует локальное Android/iOS-уведомление для напоминания.
  /// Работает автономно на устройстве (даже без Telegram и после перезагрузки).
  Future<({bool ok, String message})> scheduleReminder({
    required int id,
    required String text,
    required DateTime whenLocal,
    String? recurrence,
  }) async {
    if (!_isMobile) {
      return (
        ok: true,
        message: 'Сохранено на сервере (локальные уведомления работают на телефоне)',
      );
    }

    await init();
    final now = DateTime.now();
    var target = whenLocal;
    final matchComponents = _matchComponentsForRecurrence(recurrence);

    // Если время уже прошло для одноразового напоминания — не падаем,
    // а если оно почти сейчас (до 2 минут назад) — покажем через 5 секунд.
    if (!target.isAfter(now)) {
      if (matchComponents != null) {
        while (!target.isAfter(now)) {
          if (matchComponents == DateTimeComponents.time) {
            target = target.add(const Duration(days: 1));
          } else if (matchComponents == DateTimeComponents.dayOfWeekAndTime) {
            target = target.add(const Duration(days: 7));
          } else {
            target = DateTime(
              target.year,
              target.month + 1,
              target.day,
              target.hour,
              target.minute,
            );
          }
        }
      } else if (now.difference(target).inMinutes <= 2) {
        target = now.add(const Duration(seconds: 5));
      } else {
        return (
          ok: false,
          message: 'Время напоминания уже прошло',
        );
      }
    }

    final notifId = reminderNotificationId(id);
    final tzDate = tz.TZDateTime.from(target.toUtc(), tz.local);

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final notificationDetails = NotificationDetails(
      android: AndroidNotificationDetails(
        _reminderChannelId,
        'Напоминания Пиксельки',
        channelDescription: 'Ваши запланированные напоминания',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        playSound: true,
        enableVibration: true,
        visibility: NotificationVisibility.public,
        styleInformation: BigTextStyleInformation(text),
      ),
      iOS: iosDetails,
    );

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: notifId,
        title: 'Напоминание от Пиксельки',
        body: text,
        scheduledDate: tzDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: matchComponents,
        payload: 'reminder:$id',
      );
      debugPrint('🔔 Reminder #$id scheduled (exact) at $tzDate');
      return (
        ok: true,
        message: 'Уведомление на телефоне установлено',
      );
    } catch (exactErr) {
      debugPrint('⚠️ Exact alarm failed ($exactErr), falling back to inexact');
      try {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          id: notifId,
          title: 'Напоминание от Пиксельки',
          body: text,
          scheduledDate: tzDate,
          notificationDetails: notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: matchComponents,
          payload: 'reminder:$id',
        );
        return (
          ok: true,
          message: 'Уведомление на телефоне запланировано',
        );
      } catch (fallbackErr) {
        debugPrint('🔴 Reminder #$id schedule failed: $fallbackErr');
        return (
          ok: false,
          message: 'Не удалось поставить уведомление: $fallbackErr',
        );
      }
    }
  }

  Future<void> cancelReminder(int backendId) async {
    if (!_isMobile) return;
    await init();
    try {
      await flutterLocalNotificationsPlugin.cancel(
        id: reminderNotificationId(backendId),
      );
    } catch (e) {
      debugPrint('⚠️ Error cancelling reminder #$backendId: $e');
    }
  }

  /// Синхронизирует локальные уведомления телефона со списком напоминаний с сервера:
  /// отменяет удалённые и допланирует будущие (например, созданные через Telegram).
  Future<void> syncReminders(
    List<({int id, String text, DateTime? whenLocal, String? recurrence})>
        reminders,
  ) async {
    if (!_isMobile) return;
    await init();

    final desiredIds = <int>{};
    final now = DateTime.now();

    for (final r in reminders) {
      final nid = reminderNotificationId(r.id);
      desiredIds.add(nid);
      final when = r.whenLocal;
      if (when != null &&
          (when.isAfter(now) ||
              _matchComponentsForRecurrence(r.recurrence) != null)) {
        await scheduleReminder(
          id: r.id,
          text: r.text,
          whenLocal: when,
          recurrence: r.recurrence,
        );
      }
    }

    try {
      final pending =
          await flutterLocalNotificationsPlugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id >= _reminderIdOffset && !desiredIds.contains(p.id)) {
          await flutterLocalNotificationsPlugin.cancel(id: p.id);
        }
      }
    } catch (e) {
      debugPrint('⚠️ syncReminders cleanup error: $e');
    }
  }
}
