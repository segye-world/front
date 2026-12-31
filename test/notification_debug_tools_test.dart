import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/screen/day/my_notification_setting_screen.dart';
import 'package:segye_world/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_notification_channel.dart';

void main() {
  late FakeNotificationChannel device;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    device = FakeNotificationChannel()..install();
    await NotificationService.instance.init();
  });

  tearDown(() async {
    await NotificationService.instance.clear();
    device.uninstall();
  });

  Future<void> open(WidgetTester tester, {bool showDebugTools = true}) async {
    // 목록 맨 아래까지 한 화면에 들어오게 합니다.
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MyNotificationSettingScreen(showDebugTools: showDebugTools),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('릴리즈처럼 확인 도구를 끄면 버튼과 목록이 없다', (tester) async {
    device.addPending(id: 0, title: '오늘 하루 마무리');
    await open(tester, showDebugTools: false);

    expect(find.text('하루 마무리 알림'), findsOneWidget);
    expect(find.text('1분 뒤 테스트 알림'), findsNothing);
    expect(find.textContaining('예약된 알림'), findsNothing);
    expect(find.text('오늘 하루 마무리'), findsNothing);
  });

  testWidgets('예약된 알림이 없으면 빈 상태를 보여준다', (tester) async {
    await open(tester);

    expect(find.text('예약된 알림 0개'), findsOneWidget);
    expect(find.text('예약된 알림이 없어요.'), findsOneWidget);
  });

  testWidgets('예약된 알림의 예정 시각과 제목을 보여준다', (tester) async {
    device.addPending(
      id: 0,
      title: '오늘 하루 마무리',
      payload: '2027-01-02|2027-01-02T22:00:00.000',
    );
    await open(tester);

    expect(find.text('예약된 알림 1개'), findsOneWidget);
    expect(find.text('1/2 22:00:00'), findsOneWidget);
    expect(find.text('오늘 하루 마무리'), findsOneWidget);
  });

  testWidgets('버튼을 누르면 테스트 알림이 예약되고 목록에 나온다', (tester) async {
    await open(tester);

    await tester.tap(find.text('1분 뒤 테스트 알림'));
    await tester.pumpAndSettle();

    expect(find.text('1분 뒤 테스트 알림이 울려요.'), findsOneWidget);
    expect(find.text('예약된 알림 1개'), findsOneWidget);
    expect(find.text('테스트 알림'), findsOneWidget);
  });

  testWidgets('권한을 거절하면 예약하지 않고 설정 앱으로 안내한다', (tester) async {
    device.permitted = false;
    await open(tester);

    await tester.tap(find.text('1분 뒤 테스트 알림'));
    await tester.pumpAndSettle();

    expect(device.calls, contains('requestNotificationsPermission'));
    expect(find.text('기기 설정에서 알림을 허용해 주세요.'), findsOneWidget);
    expect(device.pending, isEmpty);
  });

  testWidgets('새로고침하면 이미 울린 알림이 목록에서 빠진다', (tester) async {
    device.addPending(id: 0, title: '오늘 하루 마무리');
    await open(tester);

    device.fire(0);
    await tester.tap(find.byTooltip('새로고침'));
    await tester.pumpAndSettle();

    expect(find.text('예약된 알림이 없어요.'), findsOneWidget);
  });
}
