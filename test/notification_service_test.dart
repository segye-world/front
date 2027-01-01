import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_notification_channel.dart';

/// 서버 조회 없이 재계산만 돌도록 모든 알림을 끈 설정.
const _allOff = {
  'notif_schedule_start': false,
  'notif_schedule_end': false,
  'notif_daily_wrap_up': false,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = NotificationService.instance;
  late FakeNotificationChannel device;

  setUp(() async {
    SharedPreferences.setMockInitialValues(_allOff);
    device = FakeNotificationChannel()..install();
    await service.init();
  });

  tearDown(() async {
    await service.clear();
    device.uninstall();
  });

  group('테스트 알림', () {
    test('1분 뒤에 실제 알림과 같은 채널과 예약 방식으로 건다', () async {
      final before = DateTime.now();
      final at = await service.scheduleTest();
      final after = DateTime.now();

      expect(at!.isBefore(before.add(const Duration(minutes: 1))), isFalse);
      expect(at.isAfter(after.add(const Duration(minutes: 1))), isFalse);
      final android =
          device.pending.values.single['platformSpecifics'] as Map;
      expect(android['channelId'], 'todo_reminders');
      expect(android['scheduleMode'], 'inexactAllowWhileIdle');
    });

    test('다시 걸면 앞서 건 테스트 알림을 대신한다', () async {
      await service.scheduleTest();
      final second = await service.scheduleTest();

      expect((await service.fetchScheduled()).single.at, second);
    });

    test('알림을 다시 계산해도 남고, 이전 실제 알림은 지워진다', () async {
      device.addPending(id: 0, title: '이전 알림');
      final at = await service.scheduleTest();

      await service.sync();

      final left = (await service.fetchScheduled()).single;
      expect(left.title, '테스트 알림');
      expect(left.at, at);
    });

    test('재계산이 도는 중에 걸어도 남는다', () async {
      final syncing = service.sync();
      final scheduling = service.scheduleTest();
      await Future.wait([syncing, scheduling]);
      await service.sync();

      expect((await service.fetchScheduled()).single.title, '테스트 알림');
    });

    test('울려서 알림창에 떠 있을 때도 재계산이 지우지 않는다', () async {
      await service.scheduleTest();
      final id = device.pending.keys.single;
      device.fire(id);

      await service.sync();

      expect(device.active, {id});
    });

    test('로그아웃하면 테스트 알림도 지운다', () async {
      await service.scheduleTest();

      await service.clear();

      expect(await service.fetchScheduled(), isEmpty);
    });
  });

  test('재계산은 이전 할 일 알림만 지우고, 모인 내역을 알리는 알림은 남긴다', () async {
    device
      ..addPending(id: 0, title: '이전 알림')
      ..active.add(1)
      ..tagged.add(2000000);

    await service.sync();

    expect(device.pending, isEmpty);
    expect(device.active, isEmpty);
    expect(device.tagged, {2000000});
  });

  test('예약 목록은 예정 시각 순이고, 시각을 모르는 이전 버전 알림은 뒤에 둔다', () async {
    device
      ..addPending(id: 0, title: '이전 버전', payload: '2027-01-01')
      ..addPending(
        id: 1,
        title: '나중',
        payload: '2027-01-02|2027-01-02T22:00:00.000',
      )
      ..addPending(
        id: 2,
        title: '먼저',
        payload: '2027-01-02|2027-01-01T23:30:00.000',
      );

    final list = await service.fetchScheduled();

    expect(list.map((n) => n.title), ['먼저', '나중', '이전 버전']);
    expect(list.first.at, DateTime(2027, 1, 1, 23, 30));
    expect(list.last.at, isNull);
  });

  test('누른 알림의 날짜는 예정 시각이 붙어 있어도 열 날짜로 읽는다', () async {
    for (final payload in [
      '2027-01-02',
      '2027-01-02|2027-01-01T23:30:00.000',
    ]) {
      device.launchPayload = payload;
      await service.init();
      expect(service.takePendingDate(), DateTime(2027, 1, 2));
    }
  });
}
