import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/routes/routes.dart';
import 'package:segye_world/services/notification_service.dart';

import 'support/fake_bank_notification_channel.dart';

void main() {
  final service = NotificationService.instance;
  late FakeBankNotificationChannel channel;

  setUp(() => channel = FakeBankNotificationChannel()..install());
  tearDown(() async {
    service.isInboxOpen = false;
    await service.clear();
    channel.uninstall();
  });

  NavigatorState navigator() => service.navigatorKey.currentState!;

  /// 화면 이름만 보여 주는 앱. 어떤 화면이 어떤 순서로 쌓이는지 확인합니다.
  Future<void> pump(WidgetTester tester, String initialRoute) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: service.navigatorKey,
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute(
          settings: RouteSettings(name: initialRoute),
          builder: (_) => Text(initialRoute),
        ),
      ],
      onGenerateRoute: (settings) => MaterialPageRoute(
        settings: settings,
        builder: (_) => Text(settings.name!),
      ),
    ));
  }

  Future<void> tapAlert(WidgetTester tester) async {
    channel.openRequested = true;
    await service.onResume();
    await tester.pumpAndSettle();
  }

  testWidgets('앱이 꺼져 있을 때 누르면 로그인을 확인한 뒤 등록 페이지를 열고, 뒤로 가면 가계부다',
      (tester) async {
    await pump(tester, Routes.session);
    await tapAlert(tester);
    expect(find.text(Routes.session), findsOneWidget);

    service.onLogin();
    navigator().pushReplacementNamed(Routes.dayDetail);
    await tester.pumpAndSettle();
    expect(find.text(Routes.transactionInbox), findsOneWidget);

    navigator().pop();
    await tester.pumpAndSettle();
    expect(find.text(Routes.cashDetail), findsOneWidget);
    expect(navigator().canPop(), isFalse);
  });

  testWidgets('로그아웃한 상태에서는 이동하지 않는다', (tester) async {
    await pump(tester, Routes.login);
    await tapAlert(tester);

    expect(find.text(Routes.login), findsOneWidget);
  });

  testWidgets('누르지 않고 돌아오면 보던 화면을 그대로 둔다', (tester) async {
    await pump(tester, Routes.mypage);
    await service.onLogin();
    await service.onResume();
    await tester.pumpAndSettle();

    expect(find.text(Routes.mypage), findsOneWidget);
  });

  testWidgets('등록 페이지가 열려 있으면 또 쌓지 않고, 입력하던 팝업도 닫지 않는다', (tester) async {
    await pump(tester, Routes.cashDetail);
    await service.onLogin();
    navigator().pushNamed(Routes.transactionInbox);
    service.isInboxOpen = true;
    await tester.pumpAndSettle();
    await tapAlert(tester);
    expect(find.text(Routes.transactionInbox), findsOneWidget);

    showDialog<void>(
      context: navigator().context,
      builder: (_) => const Text('입력 중'),
    );
    await tester.pumpAndSettle();
    await tapAlert(tester);
    expect(find.text('입력 중'), findsOneWidget);
    navigator().pop();

    navigator().pushNamed(Routes.myExpenseCategory);
    await tester.pumpAndSettle();
    await tapAlert(tester);
    expect(find.text(Routes.transactionInbox), findsOneWidget);

    navigator().pop();
    await tester.pumpAndSettle();
    expect(find.text(Routes.cashDetail), findsOneWidget);
  });
}
