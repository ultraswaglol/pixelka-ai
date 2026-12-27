import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  static const String defaultBaseUrl = 'https://prochain.duckdns.org/pixelka-api';
  static const String defaultFallbackBaseUrl =
      'https://developer-prochain.duckdns.org/pixelka-api';

  static String _getDotEnv(String key) {
    if (kIsWeb || !dotenv.isInitialized) return '';
    return dotenv.env[key] ?? '';
  }

  static String _val(String fromEnv, String dotEnvKey,
      [String defaultVal = 'URL_NOT_FOUND']) {
    if (fromEnv.isNotEmpty) return fromEnv;
    final fromDotEnv = _getDotEnv(dotEnvKey);
    if (fromDotEnv.isNotEmpty) return fromDotEnv;
    return defaultVal;
  }

  static String _normalizeBase(String raw) {
    final trimmed = raw.trim();
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static String get apiBaseUrl {
    const fromEnv = String.fromEnvironment('PIXELKA_API_BASE_URL');
    final explicit = _val(fromEnv, 'PIXELKA_API_BASE_URL', '').trim();
    if (explicit.isNotEmpty) {
      return _normalizeBase(explicit);
    }
    const chatFromEnv = String.fromEnvironment('N8N_CHAT_URL');
    final chat = _val(chatFromEnv, 'N8N_CHAT_URL', '').trim();
    if (chat.endsWith('/api/v1/chat')) {
      return _normalizeBase(chat.substring(0, chat.length - '/api/v1/chat'.length));
    }
    return defaultBaseUrl;
  }

  static String get fallbackApiBaseUrl {
    const fromEnv = String.fromEnvironment('PIXELKA_FALLBACK_API_BASE_URL');
    final explicit = _val(fromEnv, 'PIXELKA_FALLBACK_API_BASE_URL', '').trim();
    if (explicit.isNotEmpty) {
      if (explicit.toLowerCase() == 'none' || explicit.toLowerCase() == 'off') {
        return '';
      }
      return _normalizeBase(explicit);
    }
    return defaultFallbackBaseUrl;
  }

  static String? get fallbackBaseUrlIfDistinct {
    final fb = fallbackApiBaseUrl;
    if (fb.isEmpty || fb == apiBaseUrl) return null;
    return fb;
  }

  static String _deriveFromChat(String suffix) {
    final base = chatUrl;
    if (base != 'URL_NOT_FOUND' && base.endsWith('/chat')) {
      return '${base.substring(0, base.length - '/chat'.length)}$suffix';
    }
    return '$apiBaseUrl/api/v1$suffix';
  }

  static String get apiToken {
    const fromEnv = String.fromEnvironment('N8N_API_TOKEN');
    return _val(fromEnv, 'N8N_API_TOKEN', '');
  }

  static String get deviceAuthUrl => '$apiBaseUrl/api/v1/auth/device';

  static String get linkCodeUrl => '$apiBaseUrl/api/v1/auth/link_code';

  static String get loginByCodeUrl => '$apiBaseUrl/api/v1/auth/login_by_code';

  static String get pushRegisterUrl => '$apiBaseUrl/api/v1/push/register';

  static String get deleteAccountUrl => '$apiBaseUrl/api/v1/account';

  static String get toolResultUrl => _deriveFromChat('/chat/tool_result');

  static String get memoryBaseUrl => _deriveFromChat('/memory');

  static String get listsUrl => _deriveFromChat('/lists');

  static String get listsAllUrl => _deriveFromChat('/lists/all');

  static String get expensesUrl => _deriveFromChat('/expenses');

  static String get remindersUrl => _deriveFromChat('/reminders');

  static String get chatUrl {
    const fromEnv = String.fromEnvironment('N8N_CHAT_URL');
    return _val(fromEnv, 'N8N_CHAT_URL', '$apiBaseUrl/api/v1/chat');
  }

  static String get chatStreamUrl {
    const fromEnv = String.fromEnvironment('N8N_CHAT_STREAM_URL');
    final explicit = _val(fromEnv, 'N8N_CHAT_STREAM_URL', '');
    if (explicit.isNotEmpty) return explicit;
    return _deriveFromChat('/chat/stream');
  }

  static String get createUserUrl {
    const fromEnv = String.fromEnvironment('N8N_CREATE_USER_URL');
    final explicit = _val(fromEnv, 'N8N_CREATE_USER_URL', '');
    if (explicit.isNotEmpty) return explicit;
    return _deriveFromChat('/user/create');
  }

  static String get referralUrl {
    const fromEnv = String.fromEnvironment('N8N_REFERRAL_URL');
    return _val(fromEnv, 'N8N_REFERRAL_URL', _deriveFromChat('/referral'));
  }

  static String get applyReferralUrl {
    const fromEnv = String.fromEnvironment('N8N_APPLY_REFERRAL_URL');
    return _val(
        fromEnv, 'N8N_APPLY_REFERRAL_URL', _deriveFromChat('/referral/apply'));
  }

  static String get subscriptionUrl {
    const fromEnv = String.fromEnvironment('N8N_SUBSCRIPTION_URL');
    return _val(
        fromEnv, 'N8N_SUBSCRIPTION_URL', _deriveFromChat('/subscription'));
  }

  static String get paymentUrl {
    const fromEnv = String.fromEnvironment('N8N_PAYMENT_URL');
    return _val(fromEnv, 'N8N_PAYMENT_URL');
  }

  static String get sttUrl {
    const fromEnv = String.fromEnvironment('N8N_STT_URL');
    final explicit = _val(fromEnv, 'N8N_STT_URL', '');
    if (explicit.isNotEmpty) return explicit;
    return _deriveFromChat('/stt');
  }

  static String get visionUrl {
    const fromEnv = String.fromEnvironment('N8N_VISION_URL');
    final explicit = _val(fromEnv, 'N8N_VISION_URL', '');
    if (explicit.isNotEmpty) return explicit;
    return _deriveFromChat('/vision');
  }

  static String get ttsUrl {
    const fromEnv = String.fromEnvironment('N8N_TTS_URL');
    final explicit = _val(fromEnv, 'N8N_TTS_URL', '');
    if (explicit.isNotEmpty) return explicit;
    return _deriveFromChat('/tts');
  }

  static String get updateCounterUrl {
    const fromEnv = String.fromEnvironment('N8N_UPDATE_COUNTER_URL');
    return _val(fromEnv, 'N8N_UPDATE_COUNTER_URL',
        _deriveFromChat('/usage/increment'));
  }

  static String get resetLimitPaymentUrl {
    const fromEnv = String.fromEnvironment('N8N_RESET_LIMIT_PAYMENT_URL');
    return _val(fromEnv, 'N8N_RESET_LIMIT_PAYMENT_URL');
  }

  static String get tosUrl {
    const fromEnv = String.fromEnvironment('TOS_URL');
    return _val(fromEnv, 'TOS_URL', 'https://prochain.duckdns.org/tara/terms.html');
  }

  static String get privacyUrl {
    const fromEnv = String.fromEnvironment('PRIVACY_URL');
    return _val(
        fromEnv, 'PRIVACY_URL', 'https://prochain.duckdns.org/tara/privacy.html');
  }

  static String get adRewardUrl {
    const fromEnv = String.fromEnvironment('N8N_AD_REWARD_URL');
    return _val(fromEnv, 'N8N_AD_REWARD_URL', _deriveFromChat('/ad_reward'));
  }

  static String get quotaUrl => _deriveFromChat('/quota');

  static bool get adsEnabled =>
      const bool.fromEnvironment('ENABLE_ADS', defaultValue: true);

  static String get appMetricaKey {
    const fromEnv = String.fromEnvironment('APPMETRICA_API_KEY');
    return _val(fromEnv, 'APPMETRICA_API_KEY', '');
  }

  static String get rewardedAdUnitId {
    const fromEnv = String.fromEnvironment('REWARDED_AD_UNIT_ID');
    return _val(fromEnv, 'REWARDED_AD_UNIT_ID', '');
  }

  static String get appOpenAdId {
    const fromEnv = String.fromEnvironment('N8N_APP_OPEN_AD_ID');
    return _val(fromEnv, 'N8N_APP_OPEN_AD_ID', '');
  }

  static String get interstitialAdId {
    const fromEnv = String.fromEnvironment('N8N_INTERSTITIAL_AD_ID');
    return _val(fromEnv, 'N8N_INTERSTITIAL_AD_ID', '');
  }
}
