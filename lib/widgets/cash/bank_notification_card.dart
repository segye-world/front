import 'package:flutter/material.dart';

import '../../services/bank_notification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_text_styles.dart';

/// 금융 앱 알림 자동 수집을 켜고 끄는 카드.
class BankNotificationCard extends StatelessWidget {
  final BankNotificationStatus status;
  final ValueChanged<bool> onChanged;
  /// 알림 접근을 허용하는 설정을 엽니다.
  final VoidCallback onOpenSettings;

  /// 온하루가 보내는 알림 설정을 엽니다.
  final VoidCallback onOpenAlertSettings;

  const BankNotificationCard({
    super.key,
    required this.status,
    required this.onChanged,
    required this.onOpenSettings,
    required this.onOpenAlertSettings,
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
                      '금융 앱 알림 자동 수집',
                      style: AppTextStyles.body
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      '입출금·결제 알림을 자동으로 모아요.',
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
            _Warning(
              message: '기기 설정에서 온하루의 알림 접근을 허용해야 모을 수 있어요.',
              onOpenSettings: onOpenSettings,
            ),
          ],
          if (status.enabled && !status.alertAllowed) ...[
            const SizedBox(height: 10),
            _Warning(
              message: '온하루 알림이 꺼져 있어 팝업이 뜨지 않아요.',
              onOpenSettings: onOpenAlertSettings,
            ),
          ],
        ],
      ),
    );
  }
}

class _Warning extends StatelessWidget {
  final String message;
  final VoidCallback onOpenSettings;

  const _Warning({required this.message, required this.onOpenSettings});

  @override
  Widget build(BuildContext context) {
    return Container(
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
              message,
              style:
                  AppTextStyles.caption.copyWith(color: AppColors.warningText),
            ),
          ),
          TextButton(
            onPressed: onOpenSettings,
            child: const Text('설정 열기'),
          ),
        ],
      ),
    );
  }
}
