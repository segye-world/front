import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/token_storage.dart';
import 'package:segye_world/services/bank_notification_service.dart';
import 'package:segye_world/services/pending_transaction_store.dart';
import 'package:segye_world/services/transaction_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_bank_notification_channel.dart';

Map<String, Object> _collected(String id, {int amount = 60000}) => {
      'id': id,
      'direction': 'expense',
      'amount': amount,
      'time': '2026-08-29T03:55',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeBankNotificationChannel channel;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    channel = FakeBankNotificationChannel()..install();
  });
  tearDown(() => channel.uninstall());

  Future<List<String>> pendingKeys() async =>
      (await PendingTransactionStore.load()).map((item) => item.importKey).toList();

  test('모인 거래를 같은 importKey 로 대기 목록에 옮기고 기기에서 지운다', () async {
    channel.items = [_collected('a')];
    await BankNotificationService.collect();

    final item = (await PendingTransactionStore.load()).single;
    expect(item.importKey, 'a');
    expect(item.transaction.direction, TransactionDirection.expense);
    expect(item.transaction.amount, 60000);
    expect(item.transaction.time, DateTime(2026, 8, 29, 3, 55));
    expect(channel.items, isEmpty);
  });
}
