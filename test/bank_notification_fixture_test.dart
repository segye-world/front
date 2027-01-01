import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/services/transaction_parser.dart';

// 안드로이드의 BankNotificationParser 도 같은 파일로 검증합니다. 규칙을 바꾸면 양쪽을 함께 고칩니다.
void main() {
  final cases = (jsonDecode(
    File('test/fixtures/bank_notifications.json').readAsStringSync(),
  ) as List)
      .cast<Map<String, dynamic>>();

  for (final item in cases) {
    test(item['name'] as String, () {
      final transaction = TransactionParser.parse(
        title: item['title'] as String,
        body: item['body'] as String,
        receivedAt:
            DateTime.parse(item['receivedAt'] as String? ?? '2026-11-20T09:00'),
      ).transaction;

      final expected = item['expected'] as Map<String, dynamic>?;
      if (expected == null) {
        expect(transaction, isNull);
        return;
      }
      expect(transaction!.direction.name, expected['direction']);
      expect(transaction.amount, expected['amount']);
      expect(transaction.time, DateTime.parse(expected['time'] as String));
    });
  }
}
