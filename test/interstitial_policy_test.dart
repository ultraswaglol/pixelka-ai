import 'package:ai_chat/src/data/services/ads/interstitial_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InterstitialPolicy', () {
    test('respects grace period and lazy preload lead', () {
      final policy = InterstitialPolicy(
        graceMessages: 5,
        cooldown: const Duration(minutes: 8),
        minMessagesBetweenAds: 4,
        preloadLeadMessages: 1,
      );
      final t0 = DateTime(2026, 12, 27, 10, 0);

      for (var i = 1; i <= 3; i++) {
        policy.recordMessageSent();
        expect(policy.canPreload(now: t0), isFalse);
        expect(policy.canShow(now: t0), isFalse);
      }

      // 4th message: 1 message before grace threshold -> lazy preload allowed, show not yet
      policy.recordMessageSent();
      expect(policy.canPreload(now: t0), isTrue);
      expect(policy.canShow(now: t0), isFalse);

      // 5th message: grace passed -> show allowed
      policy.recordMessageSent();
      expect(policy.canShow(now: t0), isTrue);
    });

    test('enforces 8-minute cooldown and 4-message spacing after show', () {
      final policy = InterstitialPolicy(
        graceMessages: 5,
        cooldown: const Duration(minutes: 8),
        minMessagesBetweenAds: 4,
        preloadLeadMessages: 1,
        preloadCooldownWindow: const Duration(seconds: 60),
      );
      final t0 = DateTime(2026, 12, 27, 10, 0);

      for (var i = 0; i < 5; i++) {
        policy.recordMessageSent();
      }
      expect(policy.canShow(now: t0), isTrue);
      policy.markInterstitialShown(now: t0);

      // Immediately after show -> neither preload nor show allowed
      expect(policy.canPreload(now: t0), isFalse);
      expect(policy.canShow(now: t0), isFalse);

      // 4 messages sent, but only 5 minutes passed -> blocked by 8m cooldown
      for (var i = 0; i < 4; i++) {
        policy.recordMessageSent();
      }
      expect(policy.canPreload(now: t0.add(const Duration(minutes: 5))), isFalse);
      expect(policy.canShow(now: t0.add(const Duration(minutes: 5))), isFalse);

      // At 7 minutes (within 60s preload window) -> preload allowed, show still blocked
      expect(policy.canPreload(now: t0.add(const Duration(minutes: 7))), isTrue);
      expect(policy.canShow(now: t0.add(const Duration(minutes: 7))), isFalse);

      // At 8 minutes -> show allowed
      expect(policy.canShow(now: t0.add(const Duration(minutes: 8))), isTrue);
    });

    test('resets interstitial cooldown when rewarded ad is shown', () {
      final policy = InterstitialPolicy(
        graceMessages: 5,
        cooldown: const Duration(minutes: 8),
        minMessagesBetweenAds: 4,
      );
      final t0 = DateTime(2026, 12, 27, 10, 0);

      for (var i = 0; i < 5; i++) {
        policy.recordMessageSent();
      }
      expect(policy.canShow(now: t0), isTrue);

      policy.markRewardedShown(now: t0);
      expect(policy.canShow(now: t0.add(const Duration(minutes: 1))), isFalse);
      expect(policy.canShow(now: t0.add(const Duration(minutes: 8))), isFalse);

      // Needs 4 messages AND 8 minutes after Rewarded
      for (var i = 0; i < 4; i++) {
        policy.recordMessageSent();
      }
      expect(policy.canShow(now: t0.add(const Duration(minutes: 8))), isTrue);
    });
  });
}
