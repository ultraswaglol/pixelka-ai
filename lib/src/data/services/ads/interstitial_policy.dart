import 'package:hive_flutter/hive_flutter.dart';

/// Чистая политика показа и ленивой предзагрузки Interstitial-рекламы для ИИ-чата.
///
/// Правила:
/// - Грейс-период новичка: первые [graceMessages] сообщений без Interstitial.
/// - Кулдаун по времени: минимум [cooldown] (по умолчанию 8 минут) между показами.
/// - Дистанция по сообщениям: минимум [minMessagesBetweenAds] сообщений между показами.
/// - Ленивая предзагрузка [canPreload] разрешена только за [preloadLeadMessages]
///   сообщения до готовности и когда до конца кулдауна осталось ≤ [preloadCooldownWindow].
/// - После просмотра Rewarded-видео таймер и счётчик сбрасываются, чтобы не душить
///   пользователя межстраничной рекламой сразу после вознаграждаемой.
class InterstitialPolicy {
  static const String _boxName = 'ad_policy_v1';
  static const String _keyTotalMessages = 'total_messages';
  static const String _keyMessagesSinceAd = 'messages_since_ad';
  static const String _keyLastAdAtMs = 'last_ad_at_ms';

  final int graceMessages;
  final Duration cooldown;
  final int minMessagesBetweenAds;
  final int preloadLeadMessages;
  final Duration preloadCooldownWindow;

  int _totalMessages = 0;
  int _messagesSinceLastAd = 0;
  DateTime? _lastFullscreenAdAt;
  Box<dynamic>? _box;

  InterstitialPolicy({
    this.graceMessages = 5,
    this.cooldown = const Duration(minutes: 8),
    this.minMessagesBetweenAds = 4,
    this.preloadLeadMessages = 1,
    this.preloadCooldownWindow = const Duration(seconds: 60),
  });

  int get totalMessages => _totalMessages;
  int get messagesSinceLastAd => _messagesSinceLastAd;
  DateTime? get lastFullscreenAdAt => _lastFullscreenAdAt;

  Future<void> load() async {
    try {
      _box = await Hive.openBox<dynamic>(_boxName);
      _totalMessages = (_box?.get(_keyTotalMessages) as int?) ?? 0;
      _messagesSinceLastAd = (_box?.get(_keyMessagesSinceAd) as int?) ?? 0;
      final lastMs = _box?.get(_keyLastAdAtMs) as int?;
      _lastFullscreenAdAt =
          lastMs != null ? DateTime.fromMillisecondsSinceEpoch(lastMs) : null;
    } catch (_) {
      // Безопасная деградация без Hive (например, в unit-тестах)
    }
  }

  void _persist() {
    final box = _box;
    if (box == null || !box.isOpen) return;
    box.put(_keyTotalMessages, _totalMessages);
    box.put(_keyMessagesSinceAd, _messagesSinceLastAd);
    if (_lastFullscreenAdAt != null) {
      box.put(_keyLastAdAtMs, _lastFullscreenAdAt!.millisecondsSinceEpoch);
    }
  }

  /// Фиксирует отправку сообщения пользователя.
  void recordMessageSent() {
    _totalMessages++;
    _messagesSinceLastAd++;
    _persist();
  }

  bool _isGracePassed({int lead = 0}) {
    final threshold = graceMessages - lead;
    return _totalMessages >= (threshold < 1 ? 1 : threshold);
  }

  bool _isCooldownPassed(DateTime now, {Duration lead = Duration.zero}) {
    final last = _lastFullscreenAdAt;
    if (last == null) return true;
    final elapsed = now.difference(last);
    final required = cooldown - lead;
    if (required <= Duration.zero) return true;
    return elapsed >= required;
  }

  bool _isMessageSpacingPassed({int lead = 0}) {
    if (_lastFullscreenAdAt == null) return true;
    final required = minMessagesBetweenAds - lead;
    return _messagesSinceLastAd >= (required < 1 ? 1 : required);
  }

  /// Можно ли прямо сейчас показать уже загруженный Interstitial.
  bool canShow({DateTime? now}) {
    final current = now ?? DateTime.now();
    if (!_isGracePassed()) return false;
    if (!_isCooldownPassed(current)) return false;
    if (!_isMessageSpacingPassed()) return false;
    return true;
  }

  /// Можно ли запустить ленивую предзагрузку Interstitial, чтобы он был готов
  /// к следующему действию пользователя (без холостых подборов в РСЯ).
  bool canPreload({DateTime? now}) {
    final current = now ?? DateTime.now();
    if (!_isGracePassed(lead: preloadLeadMessages)) return false;
    if (!_isCooldownPassed(current, lead: preloadCooldownWindow)) return false;
    if (!_isMessageSpacingPassed(lead: preloadLeadMessages)) return false;
    return true;
  }

  /// Фиксирует успешный показ Interstitial.
  void markInterstitialShown({DateTime? now}) {
    _lastFullscreenAdAt = now ?? DateTime.now();
    _messagesSinceLastAd = 0;
    _persist();
  }

  /// Фиксирует показ Rewarded-видео: сбрасывает таймер Interstitial, чтобы
  /// пользователь не получил межстраничку сразу после просмотра видео за запросы.
  void markRewardedShown({DateTime? now}) {
    _lastFullscreenAdAt = now ?? DateTime.now();
    _messagesSinceLastAd = 0;
    _persist();
  }
}
