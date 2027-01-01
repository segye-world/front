import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/api/token_storage.dart';
import 'package:segye_world/routes/app_router.dart';
import 'package:segye_world/screen/cash/cash_detail__screen.dart';
import 'package:segye_world/screen/cash/transaction_inbox_screen.dart';
import 'package:segye_world/services/pending_transaction_store.dart';
import 'package:segye_world/services/transaction_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeServer implements HttpClientAdapter {
  List<Map<String, Object?>> records = [];
  final saved = <Map<String, dynamic>>[];
  bool failSave = false;

  /// 실패한 요청까지 포함해 등록 요청에 담긴 importKey.
  final sentImportKeys = <Object?>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (options.method == 'POST') {
      sentImportKeys.add((options.data as Map<String, dynamic>)['importKey']);
      if (failSave) return _json({'error': null}, 500);
      saved.add(options.data as Map<String, dynamic>);
      return _json({'data': _record});
    }
    if (path == '/api/v1/categories') {
      return _json({
        'data': [
          {'id': 1, 'name': '식비', 'type': 'EXPENSE'},
          {'id': 2, 'name': '월급', 'type': 'INCOME'},
        ],
      });
    }
    if (path == '/api/v1/account-records') return _json({'data': records});
    if (path.startsWith('/api/v1/budgets')) return _json({'data': null});
    return _json({'data': <Object>[]});
  }

  ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

const _record = {
  'id': 7,
  'categoryId': 1,
  'categoryName': '식비',
  'categoryType': 'EXPENSE',
  'amount': 60000,
  'transactionTime': '2026-08-29T03:55:00',
};

final _expense = ParsedTransaction(
  direction: TransactionDirection.expense,
  amount: 60000,
  time: DateTime(2026, 8, 29, 3, 55),
);

final _income = ParsedTransaction(
  direction: TransactionDirection.income,
  amount: 60000,
  time: DateTime(2026, 8, 29, 3, 55),
);

void main() {
  final dio = ApiClient.instance.dio;
  late HttpClientAdapter originalAdapter;
  late List<Interceptor> originalInterceptors;
  late _FakeServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    originalAdapter = dio.httpClientAdapter;
    server = _FakeServer();
    dio.httpClientAdapter = server;
    originalInterceptors = dio.interceptors.toList();
    dio.interceptors.clear();
  });

  tearDown(() {
    dio.httpClientAdapter = originalAdapter;
    dio.interceptors
      ..clear(keepImplyContentTypeInterceptor: false)
      ..addAll(originalInterceptors);
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: screen,
      onGenerateRoute: AppRouter.generateRoute,
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> paste(WidgetTester tester, String text) async {
    await tapText(tester, '문자 붙여넣기');
    await tester.enterText(find.byType(TextField), text);
    await tapText(tester, '읽기');
  }

  testWidgets('붙여넣은 문자는 대기 목록에만 들어가고, 원문은 저장하지 않는다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    expect(find.text('확인할 거래 0건'), findsOneWidget);

    await paste(tester, '농협 입금25,000원 08/24 20:27 301-****-1234 홍길동 잔액130,000원');

    expect(find.text('확인할 거래 1건'), findsOneWidget);
    expect(find.text('25,000원'), findsOneWidget);
    expect(server.saved, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(PendingTransactionStore.storageKey)!.single;
    for (final secret in ['홍길동', '1234', '130']) {
      expect(stored, isNot(contains(secret)));
    }
  });

  testWidgets('확인 팝업에서 등록을 눌러야 저장되고 목록에서 빠진다', (tester) async {
    await PendingTransactionStore.add(_expense);
    final importKey = (await PendingTransactionStore.load()).single.importKey;
    await pump(tester, const TransactionInboxScreen());

    await tapText(tester, '확인하기');
    expect(find.text('60000'), findsOneWidget);
    expect(find.text('03:55'), findsOneWidget);
    expect(server.saved, isEmpty);

    await tapText(tester, '확인하고 등록하기');
    expect(server.saved.single, {
      'categoryId': 1,
      'amount': 60000,
      'sourceCategoryId': 2,
      'transactionTime': '2026-08-29T03:55:00',
      'importKey': importKey,
    });
    expect(find.text('확인할 거래 0건'), findsOneWidget);
  });

  testWidgets('확인 팝업을 닫거나 저장에 실패하면 목록에 남는다', (tester) async {
    await PendingTransactionStore.add(_income);
    await pump(tester, const TransactionInboxScreen());

    await tapText(tester, '확인하기');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(server.saved, isEmpty);
    expect(find.text('확인할 거래 1건'), findsOneWidget);

    server.failSave = true;
    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');
    expect(find.text('확인할 거래 1건'), findsOneWidget);
    expect((await PendingTransactionStore.load()).single.transaction, _income);
  });

  testWidgets('응답을 못 받아 화면을 다시 열고 등록해도 같은 importKey 를 보낸다', (tester) async {
    await PendingTransactionStore.add(_expense);
    final importKey = (await PendingTransactionStore.load()).single.importKey;
    server.failSave = true;
    await pump(tester, const TransactionInboxScreen());
    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');
    expect(find.text('확인할 거래 1건'), findsOneWidget);

    server.failSave = false;
    await pump(tester, const SizedBox.shrink());
    await pump(tester, const TransactionInboxScreen());
    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');

    expect(server.sentImportKeys, [importKey, importKey]);
    expect(find.text('확인할 거래 0건'), findsOneWidget);
  });

  testWidgets('이미 등록된 거래 같으면 한 번 더 묻는다', (tester) async {
    server.records = [_record];
    await PendingTransactionStore.add(_expense);
    await pump(tester, const TransactionInboxScreen());

    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');
    expect(find.text('이미 등록된 거래 같아요'), findsOneWidget);
    await tapText(tester, '취소');
    expect(server.saved, isEmpty);

    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');
    await tapText(tester, '등록');
    expect(server.saved, hasLength(1));
  });

  testWidgets('지우면 등록하지 않고 목록에서 뺀다', (tester) async {
    await PendingTransactionStore.add(_expense);
    await pump(tester, const TransactionInboxScreen());
    await tapText(tester, '지우기');
    await tapText(tester, '지우기');
    expect(find.text('확인할 거래 0건'), findsOneWidget);
    expect(server.saved, isEmpty);
  });

  testWidgets('내 계좌끼리 옮긴 돈으로 보이면 알려 준다', (tester) async {
    await PendingTransactionStore.add(_expense);
    await pump(tester, const TransactionInboxScreen());
    final hint = find.textContaining('내 계좌끼리');
    expect(hint, findsNothing);

    await paste(tester, '농협 입금60,000원 2026/08/29 03:55');
    expect(hint, findsNWidgets(2));
  });

  testWidgets('읽지 못한 문자는 직접 입력할 수 있고, 같은 문자는 한 번만 들어간다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    await paste(tester, '안녕하세요');
    await tapText(tester, '직접 입력');
    expect(find.text('기록 저장하기'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    await paste(tester, '농협 입금25,000원 08/24 20:27');
    await paste(tester, '농협 입금25,000원 08/24 20:27');
    expect(find.text('확인할 거래 1건'), findsOneWidget);
  });

  testWidgets('가계부에서 건수를 보고 들어갈 수 있다', (tester) async {
    await PendingTransactionStore.add(_expense);
    await pump(tester, const CashDetailScreen());
    await tapText(tester, '문자·알림 등록 · 확인할 거래 1건');
    expect(find.byType(TransactionInboxScreen), findsOneWidget);
  });

  testWidgets('직접 입력한 내역은 importKey 없이 등록한다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    await paste(tester, '안녕하세요');
    await tapText(tester, '직접 입력');
    await tester.enterText(find.byType(TextField).first, '5000');
    await tapText(tester, '기록 저장하기');

    expect(server.saved.single, isNot(contains('importKey')));
  });

  test('importKey 는 거래 내용과 상관없이 정하고, 다시 불러와도 바뀌지 않는다', () async {
    await PendingTransactionStore.add(_expense);
    final first = (await PendingTransactionStore.load()).single;
    expect((await PendingTransactionStore.load()).single.importKey, first.importKey);
    expect(first.importKey, hasLength(32));

    await PendingTransactionStore.remove(first);
    await PendingTransactionStore.add(_expense);
    final again = (await PendingTransactionStore.load()).single;
    expect(again.transaction, first.transaction);
    expect(again.importKey, isNot(first.importKey));
  });

  test('로그아웃하면 대기 목록도 지운다', () async {
    await PendingTransactionStore.add(_expense);
    await TokenStorage(useSecureStorage: false).clearAll();
    expect(await PendingTransactionStore.load(), isEmpty);
  });
}
