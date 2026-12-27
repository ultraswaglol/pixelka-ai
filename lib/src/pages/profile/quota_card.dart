import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/data/services/quota_service.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

class QuotaCard extends StatefulWidget {
  const QuotaCard({super.key});

  @override
  State<QuotaCard> createState() => _QuotaCardState();
}

class _QuotaCardState extends State<QuotaCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final userId = context.read<AuthService>().userId;
      context.read<QuotaService>().refresh(userId: userId);
    });
  }

  Future<void> _onWatchAdPressed() async {
    final quotaService = context.read<QuotaService>();
    final userId = context.read<AuthService>().userId;
    final result = await quotaService.claimAdReward(
      userId: userId,
      placement: 'profile_quota_card',
    );
    if (!mounted) return;

    final String message;
    switch (result) {
      case QuotaClaimResult.success:
        message =
            'Начислено +${quotaService.quota.rewardBonus} запросов на сегодня.';
      case QuotaClaimResult.dismissed:
        message = 'Досмотрите видео до конца, чтобы получить запросы.';
      case QuotaClaimResult.adNotAvailable:
        message = 'Реклама временно недоступна. Попробуйте чуть позже.';
      case QuotaClaimResult.unsupportedPlatform:
        message = 'Просмотр рекламы доступен только в мобильном приложении.';
      case QuotaClaimResult.networkError:
        message = 'Не удалось начислить запросы. Проверьте подключение к сети.';
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final quotaService = context.watch<QuotaService>();
    final quota = quotaService.quota;

    final accentColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;
    final trackColor =
        isDark ? const Color(0x1FFFFFFF) : const Color(0x1418182A);

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: CardHeader(
                  icon: Icons.bolt_rounded,
                  title: 'Дневной лимит',
                ),
              ),
              if (quotaService.isLoading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 14),
          InfoRow(
            title: 'Осталось на сегодня',
            value: '${quota.remaining} / ${quota.totalLimit}',
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: quota.progress,
              minHeight: 6,
              backgroundColor: trackColor,
              valueColor: AlwaysStoppedAnimation<Color>(
                quota.isExhausted ? theme.colorScheme.error : accentColor,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Текст, голос, фото и файлы — 1 запрос. Генерация изображения — ${quota.imageCost} запроса. Лимит обновляется ежедневно в 00:00 UTC.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          if (quotaService.isMobileQuotaPlatform) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    quotaService.isClaimingReward ? null : _onWatchAdPressed,
                icon: quotaService.isClaimingReward
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_circle_outline_rounded, size: 20),
                label: Text(
                  quotaService.isClaimingReward
                      ? 'Загрузка рекламы...'
                      : 'Получить +${quota.rewardBonus} запросов за рекламу',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
