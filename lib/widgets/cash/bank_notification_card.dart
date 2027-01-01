import 'package:flutter/material.dart';

import '../../services/bank_notification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';

/// 은행 앱 알림 자동 수집을 켜고 끄는 카드.
class BankNotificationCard extends StatelessWidget {
  final BankNotificationStatus status;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenSettings;

  const BankNotificationCard({
    super.key,
    required this.status,
    required this.onChanged,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final needsAccess = status.enabled && !status.accessGranted;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_outlined,
                  size: AppIconSize.inline, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '은행 앱 알림 자동 수집',
                      style: AppTextStyles.body
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      '입출금 알림이 오면 확인할 거래에 자동으로 넣어요.',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              Switch(
                value: status.enabled,
                onChanged: onChanged,
                activeThumbColor: AppColors.primary,
              ),
            ],
          ),
          if (needsAccess) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: AppColors.warningBackground,
                border: Border.all(color: AppColors.warningBorder),
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '기기 설정에서 온하루의 알림 접근을 허용해야 모을 수 있어요.',
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.warningText),
                    ),
                  ),
                  TextButton(
                    onPressed: onOpenSettings,
                    child: const Text('설정 열기'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
