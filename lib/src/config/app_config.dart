import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  static String _getDotEnv(String key) {
    if (kIsWeb) return '';
    return dotenv.env[key] ?? '';
  }

  static String _val(String fromEnv, String dotEnvKey,
      [String defaultVal = 'URL_NOT_FOUND']) {
    if (fromEnv.isNotEmpty) return fromEnv;
    final fromDotEnv = _getDotEnv(dotEnvKey);
    if (fromDotEnv.isNotEmpty) return fromDotEnv;
    return defaultVal;
  }

  static String get apiToken {
    const fromEnv = String.fromEnvironment('N8N_API_TOKEN');
    return _val(fromEnv, 'N8N_API_TOKEN', '');
  }

  static String get chatUrl {
    const fromEnv = String.fromEnvironment('N8N_CHAT_URL');
    return _val(fromEnv, 'N8N_CHAT_URL');
  }

  static String get createUserUrl {
    const fromEnv = String.fromEnvironment('N8N_CREATE_USER_URL');
    return _val(fromEnv, 'N8N_CREATE_USER_URL');
  }

  static String get referralUrl {
    const fromEnv = String.fromEnvironment('N8N_REFERRAL_URL');
    return _val(fromEnv, 'N8N_REFERRAL_URL');
  }

  static String get applyReferralUrl {
    const fromEnv = String.fromEnvironment('N8N_APPLY_REFERRAL_URL');
    return _val(fromEnv, 'N8N_APPLY_REFERRAL_URL');
  }

  static String get subscriptionUrl {
    const fromEnv = String.fromEnvironment('N8N_SUBSCRIPTION_URL');
    return _val(fromEnv, 'N8N_SUBSCRIPTION_URL');
  }

  static String get paymentUrl {
    const fromEnv = String.fromEnvironment('N8N_PAYMENT_URL');
    return _val(fromEnv, 'N8N_PAYMENT_URL');
  }

  static String get sttUrl {
    const fromEnv = String.fromEnvironment('N8N_STT_URL');
    return _val(fromEnv, 'N8N_STT_URL');
  }

  static String get visionUrl {
    const fromEnv = String.fromEnvironment('N8N_VISION_URL');
    return _val(fromEnv, 'N8N_VISION_URL');
  }

  static String get ttsUrl {
    const fromEnv = String.fromEnvironment('N8N_TTS_URL');
    return _val(fromEnv, 'N8N_TTS_URL');
  }

  static String get updateCounterUrl {
    const fromEnv = String.fromEnvironment('N8N_UPDATE_COUNTER_URL');
    return _val(fromEnv, 'N8N_UPDATE_COUNTER_URL');
  }

  static String get resetLimitPaymentUrl {
    const fromEnv = String.fromEnvironment('N8N_RESET_LIMIT_PAYMENT_URL');
    return _val(fromEnv, 'N8N_RESET_LIMIT_PAYMENT_URL');
  }

  static String get tosUrl {
    const fromEnv = String.fromEnvironment('TOS_URL');
    return _val(fromEnv, 'TOS_URL');
  }

  static String get privacyUrl {
    const fromEnv = String.fromEnvironment('PRIVACY_URL');
    return _val(fromEnv, 'PRIVACY_URL');
  }

  static String get adRewardUrl {
    const fromEnv = String.fromEnvironment('N8N_AD_REWARD_URL');
    return _val(fromEnv, 'N8N_AD_REWARD_URL');
  }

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
