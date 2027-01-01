import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/screen/day/my_notification_setting_screen.dart';
import 'package:segye_world/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_notification_channel.dart';
import 'support/todo_per_day_adapter.dart';

const _exact = {'exactAllowWhileIdle'};
const _inexact = {'inexactAllowWhileIdle'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = NotificationService.instance;
  final dio = ApiClient.instance.dio;
  final originalAdapter = dio.httpClientAdapter;
  late FakeNotificationChannel device;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'notif_permission_asked': true});
    device = FakeNotificationChannel()..install();
    dio.httpClientAdapter = TodoPerDayAdapter();
    await service.init();
  });

  tearDown(() async {
    await service.clear();
    dio.httpClientAdapter = originalAdapter;
    device.uninstall();
  });

  group('예약 방식', () {
    test('권한이 있으면 정확한 알람으로 건다', () async {
      device.exactAllowed = true;
      await service.sync();
      await service.scheduleTest();

      expect(device.modes, _exact);
    });

    test('권한이 없으면 정확하지 않은 알람으로 건다', () async {
      await service.sync();
      await service.scheduleTest();

      expect(device.modes, _inexact);
    });

    test('확인한 뒤 권한이 꺼져도 정확하지 않은 알람으로 빠짐없이 건다', () async {
      await service.sync();
      final count = device.pending.length;
      device
        ..exactAllowed = true
        ..rejectExact = true;
      await service.sync();
      await service.scheduleTest();

      expect(device.pending.length, count + 1);
      expect(device.modes, _inexact);
    });
  });

  group('앱으로 돌아왔을 때', () {
    int syncs() => device.calls.where((c) => c == 'getActiveNotifications').length;

    test('권한을 켰으면 기존 예약을 정확한 알람으로 다시 건다', () async {
      await service.onLogin();
      device.exactAllowed = true;
      await service.onResume();

      expect(device.modes, _exact);
    });

    test('권한이 그대로면 다시 계산하지 않는다', () async {
      await service.onLogin();
      final before = syncs();
      await service.onResume();

      expect(syncs(), before);
    });

    test('로그아웃한 뒤에는 다시 걸지 않는다', () async {
      await service.onLogin();
      await service.clear();
      device.exactAllowed = true;
      await service.onResume();

      expect(device.pending, isEmpty);
    });
  });

  group('안내', () {
    final notice = find.textContaining('알림이 늦게 울릴 수 있어요');

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: MyNotificationSettingScreen()),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('정확한 알람 권한이 없으면 보이고, 누르면 그 설정을 연다', (tester) async {
      await open(tester);
      expect(notice, findsOneWidget);
      expect(device.calls, isNot(contains('requestExactAlarmsPermission')));

      await tester.tap(find.text('설정 열기'));
      await tester.pumpAndSettle();
      expect(device.calls, contains('requestExactAlarmsPermission'));
    });

    testWidgets('권한이 있으면 보이지 않는다', (tester) async {
      device.exactAllowed = true;
      await open(tester);

      expect(notice, findsNothing);
    });

    testWidgets('알림 권한이 없으면 그 안내만 보인다', (tester) async {
      device.permitted = false;
      await open(tester);

      expect(find.textContaining('기기 알림이 꺼져 있어'), findsOneWidget);
      expect(notice, findsNothing);
    });

    testWidgets('설정에서 켜고 돌아오면 사라진다', (tester) async {
      await open(tester);
      device.exactAllowed = true;
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(notice, findsNothing);
    });
  });
}
