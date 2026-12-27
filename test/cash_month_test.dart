import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/routes/app_router.dart';
import 'package:segye_world/screen/cash/cash_detail__screen.dart';
import 'package:segye_world/widgets/cash/month_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _key(int year, int month) => '$year-${month.toString().padLeft(2, '0')}';

/// 달마다 다른 지출·목표를 내려 주는 가짜 서버.
class _MonthlyServer implements HttpClientAdapter {
  /// 달(yyyy-MM)별 지출액과 지출 목표.
  final expenses = <String, int>{};
  final budgets = <String, int>{};

  /// 응답을 붙잡아 둘 달. 완료하면 응답이 나갑니다.
  final held = <String, Completer<void>>{};
  final failing = <String>{};
  final saved = <(String, Map<String, dynamic>)>[];

  /// 전체 보기가 조회한 시작 날짜.
  final rangeStarts = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    final query = options.uri.queryParameters;
    if (options.method != 'GET') {
      final body = options.data as Map<String, dynamic>;
      saved.add((path, body));
      if (path == '/api/v1/budgets') {
        budgets[_key(body['year'] as int, body['month'] as int)] = body['limitAmount'] as int;
        return _json({
          'data': {'id': 1, ...body},
        });
      }
      final time = body['transactionTime'] as String;
      expenses[time.substring(0, 7)] = body['amount'] as int;
      return _json({'data': _record(time.substring(0, 7))});
    }
    switch (path) {
      case '/api/v1/categories':
        return _json({
          'data': [
            {'id': 1, 'name': '식비', 'type': 'EXPENSE'},
            {'id': 2, 'name': '월급', 'type': 'INCOME'},
          ],
        });
      case '/api/v1/account-records/monthly':
        final key = _key(int.parse(query['year']!), int.parse(query['month']!));
        final fails = failing.contains(key);
        await held[key]?.future;
        if (fails) return _json({'error': null}, 500);
        return _json({
          'data': [if (expenses.containsKey(key)) _record(key)],
        });
      case '/api/v1/budgets':
        final key = _key(int.parse(query['year']!), int.parse(query['month']!));
        final limit = budgets[key];
        return _json({
          'data': limit == null
              ? null
              : {
                  'id': 1,
                  'year': int.parse(query['year']!),
                  'month': int.parse(query['month']!),
                  'limitAmount': limit,
                },
        });
      case '/api/v1/account-records':
        rangeStarts.add(query['from']!);
    }
    return _json({'data': <Object>[]});
  }

  Map<String, Object?> _record(String key) => {
        'id': 1,
        'categoryId': 1,
        'categoryName': '식비',
        'categoryType': 'EXPENSE',
        'amount': expenses[key],
        'transactionTime': '$key-10T09:00:00',
      };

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

void main() {
  final now = DateTime.now();
  final previous = DateTime(now.year, now.month - 1);
  final next = DateTime(now.year, now.month + 1);
  final thisKey = _key(now.year, now.month);
  final previousKey = _key(previous.year, previous.month);

  final dio = ApiClient.instance.dio;
  late HttpClientAdapter originalAdapter;
  late List<Interceptor> originalInterceptors;
  late _MonthlyServer server;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    originalAdapter = dio.httpClientAdapter;
    server = _MonthlyServer()
      ..expenses.addAll({thisKey: 1000, previousKey: 2000});
    dio.httpClientAdapter = server;
    // 전역 토큰 저장소가 앞 테스트의 가짜 시계에 묶여 요청이 멈추지 않도록, 인증은 거치지 않습니다.
    originalInterceptors = dio.interceptors.toList();
    dio.interceptors.clear();
  });

  tearDown(() {
    dio.httpClientAdapter = originalAdapter;
    dio.interceptors
      ..clear(keepImplyContentTypeInterceptor: false)
      ..addAll(originalInterceptors);
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      onGenerateRoute: AppRouter.generateRoute,
      home: CashDetailScreen(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> goPrevious(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
  }

  Future<void> goNext(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
  }

  /// '[label] 총 지출' 카드에 적힌 금액이 [amount] 인지 확인합니다.
  void expectExpense(String label, String amount) {
    final card = find.ancestor(
      of: find.text('$label 총 지출'),
      matching: find.byType(Column),
    ).first;
    expect(find.descendant(of: card, matching: find.text(amount)), findsOneWidget);
  }

  group('월 이동', () {
    testWidgets('이전·다음 달로 옮기면 그 달의 요약을 보여 준다', (tester) async {
      await pumpScreen(tester);
      expectExpense('이번 달', '₩1,000');

      await goPrevious(tester);
      expect(find.text(formatMonth(previous)), findsOneWidget);
      expectExpense(formatMonth(previous), '₩2,000');

      await goNext(tester);
      expectExpense('이번 달', '₩1,000');

      await goNext(tester);
      expectExpense(formatMonth(next), '₩0');
    });

    testWidgets('늦게 도착한 이전 달 결과로 화면을 덮지 않는다', (tester) async {
      await pumpScreen(tester);
      final hold = server.held[previousKey] = Completer<void>();

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      await goNext(tester);
      expectExpense('이번 달', '₩1,000');

      hold.complete();
      await tester.pumpAndSettle();
      expectExpense('이번 달', '₩1,000');
    });

    testWidgets('조회에 실패하면 다른 달의 값 대신 다시 시도를 보여 준다', (tester) async {
      server.failing.add(previousKey);
      await pumpScreen(tester);
      await goPrevious(tester);
      expect(find.text('₩1,000'), findsNothing);

      server.failing.clear();
      await tester.tap(find.text('다시 시도'));
      await tester.pumpAndSettle();
      expectExpense(formatMonth(previous), '₩2,000');
    });

    test('올해가 아닌 달은 연도를 함께 적는다', () {
      expect(formatMonth(DateTime(now.year, 3)), '3월');
      expect(formatMonth(DateTime(now.year - 1, 12)), '${now.year - 1}년 12월');
    });
  });

  group('지출 목표', () {
    testWidgets('보고 있는 달의 목표를 보여 주고 그 달에 저장한다', (tester) async {
      server.budgets[thisKey] = 50000;
      await pumpScreen(tester);
      expect(find.text('₩1,000 / ₩50,000'), findsOneWidget);

      await goPrevious(tester);
      expect(find.text('${formatMonth(previous)} 지출 목표를 설정해 보세요.'), findsOneWidget);

      await tester.tap(find.text('목표 설정'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '30000');
      await tester.tap(find.text('저장'));
      await tester.pumpAndSettle();

      expect(server.saved.single.$2, {
        'year': previous.year,
        'month': previous.month,
        'limitAmount': 30000,
      });
      expect(find.text('₩2,000 / ₩30,000'), findsOneWidget);

      // 이번 달 목표는 그대로입니다.
      await goNext(tester);
      expect(find.text('₩1,000 / ₩50,000'), findsOneWidget);
    });
  });

  group('다른 화면과 이어지기', () {
    testWidgets('전체 보기는 보고 있던 달로 열린다', (tester) async {
      await pumpScreen(tester);
      await goPrevious(tester);
      await tester.tap(find.text('전체 보기').first);
      await tester.pumpAndSettle();

      expect(server.rangeStarts, ['$previousKey-01']);
      expect(find.text(formatMonth(previous)), findsOneWidget);
    });

    testWidgets('내역을 추가하면 거래한 달로 돌아와 보여 준다', (tester) async {
      await pumpScreen(tester);
      await goPrevious(tester);
      await tester.tap(find.text('+ 수입·지출 추가'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '0'), '7000');
      await tester.tap(find.text('기록 저장하기'));
      await tester.pumpAndSettle();

      // 추가 팝업의 기본 날짜는 오늘이므로 이번 달로 옮겨집니다.
      expectExpense('이번 달', '₩7,000');
    });
  });
}
