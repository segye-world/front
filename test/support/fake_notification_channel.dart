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

  /// 안드로이드 쪽에서 tag 를 붙여 직접 띄운 알림.
  final tagged = <int>{};
  final calls = <String>[];
  bool permitted = true;

  /// 정확한 알람을 허용했다고 답할지.
  bool exactAllowed = false;

  /// 허용했다고 답한 뒤 예약할 때는 거절합니다. 그 사이 권한이 꺼진 상황입니다.
  bool rejectExact = false;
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

  static String modeOf(Map<dynamic, dynamic> request) =>
      (request['platformSpecifics'] as Map)['scheduleMode'] as String;

  /// 지금 예약된 알림들이 쓰는 예약 방식.
  Set<String> get modes => pending.values.map(modeOf).toSet();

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
      case 'canScheduleExactNotifications':
        return exactAllowed;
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
        if (rejectExact && modeOf(args as Map) == 'exactAllowWhileIdle') {
          throw PlatformException(code: 'exact_alarms_not_permitted');
        }
        pending[(args as Map)['id'] as int] = args;
        onScheduled?.call();
      case 'cancel':
        pending.remove((args as Map)['id']);
        active.remove(args['id']);
      case 'cancelAll':
        pending.clear();
        active.clear();
        tagged.clear();
      case 'pendingNotificationRequests':
        return pending.values.toList();
      case 'getActiveNotifications':
        return [
          for (final id in active) {'id': id},
          for (final id in tagged) {'id': id, 'tag': 'native'},
        ];
    }
    return null;
  }
}
