import 'package:flutter/material.dart';

import '../../theme/app_text_styles.dart';
import '../common/app_dialog.dart';
import 'supported_finance_apps.dart';

/// 금융 앱 알림 자동 수집을 켜기 전에 무엇을 읽고 어디에 두는지 알리고 동의를 받습니다.
///
/// 동의 버튼을 눌렀을 때만 true 입니다. 바깥을 누르거나 뒤로 가면 동의하지 않은 것으로 봅니다.
Future<bool> showBankNotificationConsent(
  BuildContext context, {
  required Map<String, List<String>> apps,
}) async {
  final agreed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AppDialog(
      title: '금융 앱 알림을 읽어도 될까요?',
      content: ConstrainedBox(
        // 글자를 크게 쓰는 기기에서도 버튼이 화면 밖으로 밀리지 않게 합니다.
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.5),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const _ConsentItem(
                title: '읽는 알림',
                body: '은행, 카드, 간편결제, 증권 앱의 알림에서 입금·출금·결제 내역을 찾아요. 온하루를 쓰지 않을 때 온 알림도 읽어요.',
              ),
              SupportedFinanceApps(apps: apps),
              const _ConsentItem(
                title: '읽지 않는 알림',
                body: '카카오톡 같은 메신저와 문자는 읽지 않아요.',
              ),
              const _ConsentItem(
                title: '모으는 정보',
                body: '금액, 시각, 수입·지출 구분, 앱 이름만 저장해요. 알림 원문, 계좌번호, 잔액은 저장하지 않아요.',
              ),
              const _ConsentItem(
                title: '저장하는 곳',
                body: '이 휴대폰에만 모아 두고, 직접 확인해 등록한 거래만 서버에 저장해요.',
              ),
              const Text(
                '새 내역이 모이면 온하루 알림으로 알려드려요.\n이어서 열리는 기기 설정에서 온하루의 알림 접근을 허용해 주세요. 언제든지 끌 수 있어요.',
                style: AppTextStyles.caption,
              ),
            ],
          ),
        ),
      ),
      confirmLabel: '동의하고 켜기',
      onConfirm: () => Navigator.pop(ctx, true),
    ),
  );
  return agreed == true;
}

class _ConsentItem extends StatelessWidget {
  final String title;
  final String body;

  const _ConsentItem({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTextStyles.label),
          const SizedBox(height: 4),
          Text(body, style: AppTextStyles.body),
        ],
      ),
    );
  }
}
