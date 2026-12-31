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
class _TodoPerDayAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final date = options.uri.queryParameters['date'];
    final data = [
      if (options.path.contains('/todos'))
        {'id': 1, 'label': '할 일', 'isDone': false, 'date': date},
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
