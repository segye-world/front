import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_icon_sizes.dart';
import '../../theme/app_text_styles.dart';

/// 보고 있는 달을 보여 주고 이전·다음 달로 옮기는 선택기.
class MonthSelector extends StatelessWidget {
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  const MonthSelector({
    super.key,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        InkWell(onTap: onPrevious, child: const Icon(Icons.chevron_left, size: AppIconSize.inline, color: AppColors.textPrimary)),
        const SizedBox(width: 12),
        Text(formatMonth(month), style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(width: 12),
        InkWell(onTap: onNext, child: const Icon(Icons.chevron_right, size: AppIconSize.inline, color: AppColors.textPrimary)),
      ],
    );
  }
}

/// `11월` 처럼 적고, 올해가 아니면 `2025년 11월` 처럼 연도를 붙입니다.
String formatMonth(DateTime month) => month.year == DateTime.now().year
    ? '${month.month}월'
    : '${month.year}년 ${month.month}월';
