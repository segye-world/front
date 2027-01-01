import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/token_storage.dart';
import 'package:segye_world/services/bank_notification_service.dart';
import 'package:segye_world/services/pending_transaction_store.dart';
import 'package:segye_world/services/transaction_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_bank_notification_channel.dart';

Map<String, Object> _collected(String id, {int amount = 60000, String? source}) => {
      'id': id,
      'direction': 'expense',
      'amount': amount,
      'time': '2026-08-29T03:55',
      if (source != null) 'source': source,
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

  test('알림을 보낸 앱 이름을 함께 저장하고, 이름이 없어도 읽는다', () async {
    channel.items = [
      _collected('a', source: '카카오톡'),
      _collected('b', amount: 5000),
    ];
    await BankNotificationService.collect();

    final items = await PendingTransactionStore.load();
    expect({for (final item in items) item.importKey: item.source},
        {'a': '카카오톡', 'b': null});
  });

  test('기기에서 지우지 못해 다시 가져와도 한 번만 들어간다', () async {
    channel.items = [_collected('a')];
    channel.failing.add('remove');
    await BankNotificationService.collect();
    channel.failing.clear();
    await BankNotificationService.collect();

    expect(await pendingKeys(), ['a']);
    expect(channel.items, isEmpty);
  });

  test('앱 두 개가 같은 거래를 알려도 마음대로 지우지 않는다', () async {
    channel.items = [
      _collected('a', source: 'KB Pay'),
      _collected('b', source: 'KB스타뱅킹'),
    ];
    await BankNotificationService.collect();

    expect(await pendingKeys(), unorderedEquals(['a', 'b']));
    expect(channel.items, isEmpty);
  });

  test('여러 화면이 동시에 가져오고 붙여넣어도 거래를 잃지 않는다', () async {
    channel.items = [_collected('a'), _collected('b', amount: 5000)];
    await Future.wait([
      BankNotificationService.collect(),
      PendingTransactionStore.add(ParsedTransaction(
        direction: TransactionDirection.income,
        amount: 300,
        time: DateTime(2026, 8, 30),
      )),
      BankNotificationService.collect(),
    ]);

    final keys = await pendingKeys();
    expect(keys, hasLength(3));
    expect(keys, containsAll(['a', 'b']));
  });

  test('가져오지 못해도 기존 대기 목록은 그대로 쓴다', () async {
    channel.items = [_collected('a')];
    await BankNotificationService.collect();
    channel.failing.add('read');
    await BankNotificationService.collect();

    expect(await pendingKeys(), ['a']);
  });

  test('로그아웃하면 모은 거래를 지우고 수집을 끈다', () async {
    channel
      ..enabled = true
      ..items = [_collected('a')];
    await TokenStorage(useSecureStorage: false).clearAll();

    expect(channel.enabled, isFalse);
    expect(channel.items, isEmpty);
  });

  test('가져오는 도중에 로그아웃해도 대기 목록에 남지 않는다', () async {
    channel.items = [_collected('a')];
    await Future.wait([
      BankNotificationService.collect(),
      TokenStorage(useSecureStorage: false).clearAll(),
    ]);

    expect(await pendingKeys(), isEmpty);
  });

  test('수집을 끄지 못해도 로그아웃은 끝난다', () async {
    SharedPreferences.setMockInitialValues({'auth_token': 'member-token'});
    channel.failing.add('clear');
    final storage = TokenStorage(useSecureStorage: false);
    await storage.clearAll();

    expect(await storage.read(), isNull);
  });

  test('지원하지 않는 기기에서는 기기 기능을 부르지 않는다', () async {
    BankNotificationService.debugSupported = false;
    await BankNotificationService.collect();
    await BankNotificationService.clear();

    expect(channel.calls, isEmpty);
  });
}
