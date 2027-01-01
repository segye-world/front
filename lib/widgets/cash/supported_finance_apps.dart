import 'package:flutter/material.dart';

import '../../theme/app_text_styles.dart';

/// 알림을 읽는 앱의 이름을 펼쳐 보는 목록.
class SupportedFinanceApps extends StatelessWidget {
  /// 은행, 카드 같은 종류별 앱 이름.
  final Map<String, List<String>> apps;

  const SupportedFinanceApps({super.key, required this.apps});

  @override
  Widget build(BuildContext context) {
    final count = apps.values.fold(0, (sum, names) => sum + names.length);
    return Theme(
      // 펼쳤을 때 위아래에 생기는 구분선을 없앱니다.
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        title: Text('읽는 앱 $count개 보기', style: AppTextStyles.label),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final MapEntry(key: group, value: names) in apps.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '$group: ${names.join(', ')}',
                style: AppTextStyles.caption,
              ),
            ),
        ],
      ),
    );
  }
}
