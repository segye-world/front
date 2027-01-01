import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'pending_transaction_store.dart';
import 'task_queue.dart';
import 'transaction_parser.dart';

/// 금융 앱 알림 자동 수집 상태.
class BankNotificationStatus {
  /// 앱에서 자동 수집을 켰는지.
  final bool enabled;

  /// 기기 설정에서 알림 접근을 허용했는지.
  final bool accessGranted;

  /// 온하루가 모인 내역을 알림으로 알릴 수 있는지.
  final bool alertAllowed;

  /// 알림을 읽는 앱의 이름. 은행, 카드 같은 종류별로 묶습니다.
  final Map<String, List<String>> apps;

  const BankNotificationStatus({
    required this.enabled,
    required this.accessGranted,
    required this.alertAllowed,
    required this.apps,
  });
}

/// 은행·카드·간편결제·증권 앱의 입출금과 결제 알림을 자동으로 모으는 기능. 안드로이드에서만 쓸 수 있습니다.
///
/// 알림은 안드로이드 서비스가 읽습니다. 앱이 꺼져 있어도 모이며,
/// 앱을 열면 [collect] 로 확인 대기 목록에 옮깁니다. 서버에는 보내지 않습니다.
class BankNotificationService {
  BankNotificationService._();

  static const _channel = MethodChannel('com.onharu.app/bank_notifications');

  // 옮기는 도중에 로그아웃하면, 지운 거래가 다시 저장되지 않도록 차례로 처리합니다.
  static final _tasks = TaskQueue();

  @visibleForTesting
  static bool? debugSupported;

  static bool get isSupported =>
      debugSupported ?? (!kIsWeb && Platform.isAndroid);

  static Future<BankNotificationStatus> fetchStatus() async {
    final status = await _channel.invokeMapMethod<String, Object>('status');
    return BankNotificationStatus(
      enabled: status!['enabled'] as bool,
      accessGranted: status['accessGranted'] as bool,
      alertAllowed: status['alertAllowed'] as bool,
      apps: (status['apps'] as Map).map(
        (group, names) => MapEntry(group as String, (names as List).cast<String>()),
      ),
    );
  }

  static Future<void> setEnabled(bool enabled) =>
      _channel.invokeMethod<void>('setEnabled', enabled);

  /// 알림 접근을 허용하는 기기 설정 화면을 엽니다.
  static Future<void> openSettings() =>
      _channel.invokeMethod<void>('openSettings');

  /// 모인 내역을 알리는 팝업 알림을 눌러 앱을 열었는지. 한 번만 true 입니다.
  static Future<bool> takeOpenRequest() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('takeOpenRequest') ?? false;
  }

  /// 모인 내역을 화면에서 보여 준 뒤 팝업 알림을 지웁니다.
  static Future<void> dismissAlert() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('dismissAlert');
    } on PlatformException catch (e) {
      debugPrint('[BankNotification] 팝업 알림을 지우지 못했습니다: ${e.code}');
    }
  }

  /// 모인 거래를 확인 대기 목록으로 옮깁니다. 실패하면 다음에 다시 옮깁니다.
  static Future<void> collect() async {
    if (!isSupported) return;
    try {
      await _tasks.run(_collect);
    } catch (e) {
      // 가져오지 못해도 이미 있는 대기 목록은 쓸 수 있어야 합니다.
      debugPrint('[BankNotification] 모은 거래를 가져오지 못했습니다: ${e.runtimeType}');
    }
  }

  static Future<void> _collect() async {
    final items = await _channel.invokeListMethod<Map<Object?, Object?>>('read');
    if (items == null || items.isEmpty) return;
    final collected = items.map(_decode).toList();
    // 저장한 뒤에 지워야 도중에 앱이 꺼져도 거래를 잃지 않습니다.
    await PendingTransactionStore.addCollected(collected);
    await _channel.invokeMethod<void>(
      'remove',
      collected.map((item) => item.importKey).toList(),
    );
  }

  /// 아직 옮기지 않은 거래를 지우고 자동 수집도 끕니다.
  static Future<void> clear() async {
    if (!isSupported) return;
    await _tasks.run(() => _channel.invokeMethod<void>('clear'));
  }

  static PendingTransaction _decode(Map<Object?, Object?> item) =>
      PendingTransaction(
        transaction: ParsedTransaction(
          direction:
              TransactionDirection.values.byName(item['direction'] as String),
          amount: item['amount'] as int,
          time: DateTime.parse(item['time'] as String),
        ),
        importKey: item['id'] as String,
        source: item['source'] as String?,
      );
}
