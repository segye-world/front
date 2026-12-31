import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// 기기 알림 플러그인을 대신하는 가짜 채널. 예약된 알림과 떠 있는 알림을 메모리에 둡니다.
class FakeNotificationChannel {
  static const _channel = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );

  final pending = <int, Map<dynamic, dynamic>>{};
  final active = <int>{};
  final calls = <String>[];
  bool permitted = true;
  String? launchPayload;
  void Function()? onScheduled;

  void install() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, _handle);
  }

  void uninstall() => TestDefaultBinaryMessengerBinding
      .instance
      .defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null);

  void addPending({
    required int id,
    required String title,
    String payload = '2027-01-01|2027-01-01T22:00:00.000',
  }) => pending[id] = {'id': id, 'title': title, 'payload': payload};

  /// 예약된 알림이 울려 알림창에 뜬 상태로 바꿉니다.
  void fire(int id) {
    pending.remove(id);
    active.add(id);
  }

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    final args = call.arguments;
    switch (call.method) {
      case 'initialize':
        return true;
      case 'areNotificationsEnabled':
      case 'requestNotificationsPermission':
        return permitted;
      case 'getNotificationAppLaunchDetails':
        return {
          'notificationLaunchedApp': launchPayload != null,
          'notificationResponse': {
            'notificationId': 0,
            'notificationResponseType': 0,
            'payload': launchPayload,
          },
        };
      case 'zonedSchedule':
        pending[(args as Map)['id'] as int] = args;
        onScheduled?.call();
      case 'cancel':
        pending.remove((args as Map)['id']);
        active.remove(args['id']);
      case 'cancelAll':
        pending.clear();
        active.clear();
      case 'pendingNotificationRequests':
        return pending.values.toList();
      case 'getActiveNotifications':
        return [
          for (final id in active) {'id': id},
        ];
    }
    return null;
  }
}
