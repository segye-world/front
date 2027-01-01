import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/services/bank_notification_service.dart';

/// 안드로이드 은행 알림 수집 채널을 대신하는 가짜 채널.
class FakeBankNotificationChannel {
  static const _channel = MethodChannel('com.onharu.app/bank_notifications');

  bool enabled = false;
  bool accessGranted = false;
  List<Map<String, Object>> items = [];
  bool alertAllowed = true;
  bool openRequested = false;
  final calls = <String>[];

  /// 여기 있는 이름의 호출은 오류로 답합니다.
  final failing = <String>{};

  void install() {
    BankNotificationService.debugSupported = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, _handle);
  }

  void uninstall() {
    BankNotificationService.debugSupported = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  }

  Future<Object?> _handle(MethodCall call) async {
    calls.add(call.method);
    if (failing.contains(call.method)) {
      throw PlatformException(code: 'BANK_NOTIFICATIONS');
    }
    switch (call.method) {
      case 'status':
        return {
          'enabled': enabled,
          'accessGranted': accessGranted,
          'alertAllowed': alertAllowed,
          'apps': {
            '은행': ['카카오뱅크', 'KB스타뱅킹'],
            '카드': ['KB Pay'],
          },
        };
      case 'setEnabled':
        enabled = call.arguments as bool;
      case 'takeOpenRequest':
        final requested = openRequested;
        openRequested = false;
        return requested;
      case 'read':
        return items;
      case 'remove':
        final ids = call.arguments as List;
        items = items.where((item) => !ids.contains(item['id'])).toList();
      case 'clear':
        items = [];
        enabled = false;
    }
    return null;
  }
}
