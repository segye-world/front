import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'task_queue.dart';
import 'transaction_parser.dart';

/// 확인을 기다리는 거래 한 건.
class PendingTransaction {
  final ParsedTransaction transaction;

  /// 등록 요청에 함께 보내는 값. 응답을 못 받아 다시 등록해도 서버가 한 번만 저장하게 합니다.
  ///
  /// 금액과 시각이 같은 실제 거래를 막지 않도록 거래 내용과 상관없이 정합니다.
  final String importKey;

  /// 알림을 보낸 앱의 이름. 직접 붙여넣은 거래에는 없습니다.
  final String? source;

  const PendingTransaction({
    required this.transaction,
    required this.importKey,
    this.source,
  });
}

/// 문자·알림에서 읽었지만 아직 사용자가 확인하지 않은 거래. 기기에만 둡니다.
///
/// 사용자가 확인하기 전에는 서버로 보내지 않습니다.
/// 원문에는 계좌번호와 잔액이 있으므로 읽어 낸 값만 저장합니다.
class PendingTransactionStore {
  PendingTransactionStore._();

  /// 로그아웃하면 다음 사용자에게 보이지 않도록 로그인 정보와 함께 지웁니다.
  static const storageKey = 'pending_transactions';

  static final _writes = TaskQueue();

  /// 거래 시각이 최근인 순서로 돌려줍니다.
  static Future<List<PendingTransaction>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final items = (prefs.getStringList(storageKey) ?? const [])
        .map((item) => _decode(jsonDecode(item) as Map<String, dynamic>))
        .toList();
    return items..sort((a, b) => b.transaction.time.compareTo(a.transaction.time));
  }

  /// 같은 거래가 이미 있으면 넣지 않고 false 를 돌려줍니다.
  static Future<bool> add(ParsedTransaction transaction) => _writes.run(() async {
        final items = await load();
        if (items.any((item) => item.transaction == transaction)) return false;
        await _save([
          ...items,
          PendingTransaction(transaction: transaction, importKey: _newImportKey()),
        ]);
        return true;
      });

  /// 휴대폰에서 자동으로 모은 거래를 넣습니다. 이미 가져온 거래는 건너뜁니다.
  ///
  /// 금액과 시각이 같아도 서로 다른 거래일 수 있으므로 지우지 않고 확인 화면에서 물어봅니다.
  /// 모을 때 정한 importKey 를 그대로 써서, 같은 거래를 다시 가져와도 한 번만 등록되게 합니다.
  static Future<void> addCollected(List<PendingTransaction> collected) =>
      _writes.run(() async {
        final items = await load();
        for (final pending in collected) {
          final exists = items.any((item) =>
              item.importKey == pending.importKey);
          if (!exists) items.add(pending);
        }
        await _save(items);
      });

  static Future<void> remove(PendingTransaction pending) => _writes.run(() async {
        final items = await load();
        await _save(
            items..removeWhere((item) => item.importKey == pending.importKey));
      });

  static Future<void> _save(List<PendingTransaction> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      storageKey,
      items.map((item) => jsonEncode(_encode(item))).toList(),
    );
  }

  static String _newImportKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Map<String, dynamic> _encode(PendingTransaction item) => {
        'direction': item.transaction.direction.name,
        'amount': item.transaction.amount,
        'time': item.transaction.time.toIso8601String(),
        'importKey': item.importKey,
        if (item.source != null) 'source': item.source,
      };

  static PendingTransaction _decode(Map<String, dynamic> json) =>
      PendingTransaction(
        transaction: ParsedTransaction(
          direction:
              TransactionDirection.values.byName(json['direction'] as String),
          amount: json['amount'] as int,
          time: DateTime.parse(json['time'] as String),
        ),
        importKey: json['importKey'] as String,
        source: json['source'] as String?,
      );
}
