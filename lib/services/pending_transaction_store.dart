import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'transaction_parser.dart';

/// 문자·알림에서 읽었지만 아직 사용자가 확인하지 않은 거래. 기기에만 둡니다.
///
/// 사용자가 확인하기 전에는 서버로 보내지 않습니다.
/// 원문에는 계좌번호와 잔액이 있으므로 읽어 낸 값만 저장합니다.
class PendingTransactionStore {
  PendingTransactionStore._();

  /// 로그아웃하면 다음 사용자에게 보이지 않도록 로그인 정보와 함께 지웁니다.
  static const storageKey = 'pending_transactions';

  /// 거래 시각이 최근인 순서로 돌려줍니다.
  static Future<List<ParsedTransaction>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final items = (prefs.getStringList(storageKey) ?? const [])
        .map((item) => _decode(jsonDecode(item) as Map<String, dynamic>))
        .toList();
    return items..sort((a, b) => b.time.compareTo(a.time));
  }

  /// 같은 거래가 이미 있으면 넣지 않고 false 를 돌려줍니다.
  static Future<bool> add(ParsedTransaction transaction) async {
    final items = await load();
    if (items.contains(transaction)) return false;
    await _save([...items, transaction]);
    return true;
  }

  static Future<void> remove(ParsedTransaction transaction) async {
    final items = await load();
    await _save(items..remove(transaction));
  }

  static Future<void> _save(List<ParsedTransaction> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      storageKey,
      items.map((item) => jsonEncode(_encode(item))).toList(),
    );
  }

  static Map<String, dynamic> _encode(ParsedTransaction item) => {
        'direction': item.direction.name,
        'amount': item.amount,
        'time': item.time.toIso8601String(),
      };

  static ParsedTransaction _decode(Map<String, dynamic> json) =>
      ParsedTransaction(
        direction:
            TransactionDirection.values.byName(json['direction'] as String),
        amount: json['amount'] as int,
        time: DateTime.parse(json['time'] as String),
      );
}
