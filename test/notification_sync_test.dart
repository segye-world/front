import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/services/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_notification_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = NotificationService.instance;
  final dio = ApiClient.instance.dio;
  final originalAdapter = dio.httpClientAdapter;
  late FakeNotificationChannel device;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    device = FakeNotificationChannel()..install();
    dio.httpClientAdapter = _TodoPerDayAdapter();
    await service.init();
  });

  tearDown(() async {
    await service.clear();
    dio.httpClientAdapter = originalAdapter;
    device.uninstall();
  });

  test('재계산하면 남은 할 일이 있는 날마다 마무리 알림을 건다', () async {
    await service.sync();

    // 22시가 지난 뒤에 돌리면 오늘 몫은 빠집니다.
    expect(device.pending.length, inInclusiveRange(6, 7));
  });

  test('예정 시각이 지났지만 아직 울리지 않은 알림은 재계산해도 곧 울린다', () async {
    // Android 는 정확하지 않은 알람을 예정보다 늦게 울릴 수 있습니다.
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day, now.hour, now.minute - 1);
    final adapter = _TodoPerDayAdapter(
      startMinute: now.hour * 60 + now.minute - 1 + 30,
    );
    dio.httpClientAdapter = adapter;
    final title = '30분 뒤 「일정」 시작';
    final dueText = due.toIso8601String();
    device.addPending(id: 0, title: title, payload: '2027-01-01|$dueText');

    await service.sync();

    final kept = (await service.fetchScheduled()).first;
    expect(kept.title, title);
    expect(kept.at, due);
    final ringAt = DateTime.parse(
      device.pending[kept.id]!['scheduledDateTimeISO8601'] as String,
    );
    expect(ringAt.isAfter(now), isTrue);
    expect(ringAt.difference(now), lessThan(const Duration(minutes: 1)));
  });

  test('한 시간 넘게 지난 알림은 기기에 기록이 남아 있어도 다시 울리지 않는다', () async {
    // 강제 종료처럼 알람만 지워진 경우 예약 기록은 남아 있습니다.
    final now = DateTime.now();
    final due = DateTime(now.year, now.month, now.day, now.hour, now.minute - 61);
    dio.httpClientAdapter = _TodoPerDayAdapter(
      startMinute: now.hour * 60 + now.minute - 61 + 30,
    );
    device.addPending(
      id: 0,
      title: '30분 뒤 「일정」 시작',
      payload: '2027-01-01|${due.toIso8601String()}',
    );

    await service.sync();

    expect(
      (await service.fetchScheduled()).where((n) => !n.at!.isAfter(now)),
      isEmpty,
    );
  });

  test('알림을 거는 도중 로그아웃하면 남은 알림을 더 걸지 않는다', () async {
    final firstScheduled = Completer<void>();
    device.onScheduled = () {
      if (!firstScheduled.isCompleted) firstScheduled.complete();
    };

    final syncing = service.sync();
    await firstScheduled.future;
    await service.clear();
    await syncing;

    expect(device.pending, isEmpty);
  });
}

/// 날짜마다 끝내지 못한 할 일을 하나씩 돌려줍니다.
/// [startMinute] 을 주면 그 시각에 시작하는 일정도 날마다 하나씩 돌려줍니다.
class _TodoPerDayAdapter implements HttpClientAdapter {
  _TodoPerDayAdapter({this.startMinute});

  final int? startMinute;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final date = options.uri.queryParameters['date'];
    final data = [
      if (options.path.contains('/todos'))
        {
          'id': 1,
          'scheduleId': 1,
          'label': '할 일',
          'isDone': false,
          'date': date,
        },
      if (options.path.contains('/schedules') && startMinute != null)
        {
          'id': 1,
          'title': '일정',
          'date': date,
          'startMinute': startMinute,
          'endMinute': startMinute! + 60,
          'colorHex': '#F7A5A5',
        },
    ];
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
