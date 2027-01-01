import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/screen/cash/cash_detail__screen.dart';
import 'package:segye_world/screen/cash/transaction_inbox_screen.dart';
import 'package:segye_world/services/bank_notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_bank_notification_channel.dart';

class _FakeServer implements HttpClientAdapter {
  final saved = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    Object? data = <Object>[];
    if (options.method == 'POST') {
      saved.add(options.data as Map<String, dynamic>);
      data = {
        'id': 7,
        'categoryId': 1,
        'categoryName': '식비',
        'categoryType': 'EXPENSE',
        'amount': 60000,
        'transactionTime': '2026-08-29T03:55:00',
      };
    } else if (path == '/api/v1/categories') {
      data = [
        {'id': 1, 'name': '식비', 'type': 'EXPENSE'},
        {'id': 2, 'name': '월급', 'type': 'INCOME'},
      ];
    } else if (path.startsWith('/api/v1/budgets')) {
      data = null;
    }
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _collected = {
  'id': 'a',
  'direction': 'expense',
  'amount': 60000,
  'time': '2026-08-29T03:55',
  'source': 'KB Pay',
};

void main() {
  final dio = ApiClient.instance.dio;
  late HttpClientAdapter originalAdapter;
  late List<Interceptor> originalInterceptors;
  late _FakeServer server;
  late FakeBankNotificationChannel channel;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    originalAdapter = dio.httpClientAdapter;
    server = _FakeServer();
    dio.httpClientAdapter = server;
    originalInterceptors = dio.interceptors.toList();
    dio.interceptors.clear();
    channel = FakeBankNotificationChannel()..install();
  });

  tearDown(() {
    dio.httpClientAdapter = originalAdapter;
    dio.interceptors
      ..clear(keepImplyContentTypeInterceptor: false)
      ..addAll(originalInterceptors);
    channel.uninstall();
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  Future<void> resume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapSwitch(WidgetTester tester) async {
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
  }

  bool switchValue(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  testWidgets('동의하기 전에는 켜지 않고, 취소하거나 바깥을 누르면 꺼진 채로 둔다', (tester) async {
    await pump(tester, const TransactionInboxScreen());

    await tapSwitch(tester);
    expect(find.text('금융 앱 알림을 읽어도 될까요?'), findsOneWidget);
    expect(channel.enabled, isFalse);
    expect(find.textContaining('메신저와 문자는 읽지 않아요'), findsOneWidget);
    await tapText(tester, '읽는 앱 3개 보기');
    expect(find.text('은행: 카카오뱅크, KB스타뱅킹'), findsOneWidget);
    await tapText(tester, '취소');
    expect(switchValue(tester), isFalse);

    await tapSwitch(tester);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(switchValue(tester), isFalse);
    expect(channel.calls, isNot(contains('setEnabled')));
  });

  testWidgets('동의하면 켜고, 알림 접근이 없으면 설정을 연 뒤 돌아왔을 때 안내를 지운다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    await tapSwitch(tester);
    await tapText(tester, '동의하고 켜기');

    expect(channel.enabled, isTrue);
    expect(channel.calls, contains('openSettings'));
    expect(find.text('설정 열기'), findsOneWidget);

    channel.accessGranted = true;
    await resume(tester);
    expect(find.text('설정 열기'), findsNothing);
    expect(switchValue(tester), isTrue);
  });

  testWidgets('이미 알림 접근을 허용했으면 설정을 열지 않는다', (tester) async {
    channel.accessGranted = true;
    await pump(tester, const TransactionInboxScreen());
    await tapSwitch(tester);
    await tapText(tester, '동의하고 켜기');

    expect(channel.enabled, isTrue);
    expect(channel.calls, isNot(contains('openSettings')));
  });

  testWidgets('온하루 알림이 꺼져 있으면 수집 중에도 카드에서 안내한다', (tester) async {
    channel
      ..enabled = true
      ..accessGranted = true
      ..alertAllowed = false;
    await pump(tester, const TransactionInboxScreen());
    expect(find.text('온하루 알림이 꺼져 있어 팝업이 뜨지 않아요.'), findsOneWidget);

    channel.alertAllowed = true;
    await resume(tester);
    expect(find.text('온하루 알림이 꺼져 있어 팝업이 뜨지 않아요.'), findsNothing);
  });

  testWidgets('온하루 알림을 거부해도 수집은 켜진다', (tester) async {
    channel.alertAllowed = false;
    await pump(tester, const TransactionInboxScreen());
    await tapSwitch(tester);
    await tapText(tester, '동의하고 켜기');

    expect(switchValue(tester), isTrue);
    expect(channel.calls, contains('openSettings'));
  });

  testWidgets('등록 페이지를 열면 팝업 알림을 지우고, 가계부만 열면 남긴다', (tester) async {
    await pump(tester, const CashDetailScreen());
    expect(channel.calls, isNot(contains('dismissAlert')));

    await pump(tester, const TransactionInboxScreen());
    expect(channel.calls, contains('dismissAlert'));
  });

  testWidgets('끄면 바로 수집을 멈추고 이미 모인 거래는 남긴다', (tester) async {
    channel
      ..enabled = true
      ..accessGranted = true
      ..items = [_collected];
    await pump(tester, const TransactionInboxScreen());
    await tapSwitch(tester);

    expect(channel.enabled, isFalse);
    expect(find.text('확인할 거래 1건'), findsOneWidget);
  });

  testWidgets('켜지 못하면 꺼진 채로 두고 알려 준다', (tester) async {
    channel.failing.add('setEnabled');
    await pump(tester, const TransactionInboxScreen());
    await tapSwitch(tester);
    await tapText(tester, '동의하고 켜기');

    expect(switchValue(tester), isFalse);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('앱으로 돌아오면 모인 거래를 보여주고, 등록해야만 같은 importKey 로 저장한다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    expect(find.text('확인할 거래 0건'), findsOneWidget);

    channel.items = [_collected];
    await resume(tester);
    expect(find.text('확인할 거래 1건'), findsOneWidget);
    expect(find.text('KB Pay'), findsOneWidget);
    expect(server.saved, isEmpty);

    await tapText(tester, '확인하기');
    await tapText(tester, '확인하고 등록하기');
    expect(server.saved.single['importKey'], 'a');
    expect(server.saved.single.toString(), isNot(contains('KB Pay')));
    expect(find.text('확인할 거래 0건'), findsOneWidget);
  });

  testWidgets('금액과 시각이 비슷한 거래가 둘이면 지우지 않고 알려 준다', (tester) async {
    channel.items = [
      _collected,
      {..._collected, 'id': 'b', 'time': '2026-08-29T03:57'},
      {..._collected, 'id': 'c', 'time': '2026-08-29T04:30'},
    ];
    await pump(tester, const TransactionInboxScreen());

    expect(find.text('확인할 거래 3건'), findsOneWidget);
    expect(find.textContaining('같은 거래일 수 있어요'), findsNWidgets(2));
  });

  testWidgets('당겨서 새로고침하면 모인 거래를 보여준다', (tester) async {
    await pump(tester, const TransactionInboxScreen());
    channel.items = [_collected];
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(find.text('확인할 거래 1건'), findsOneWidget);
  });

  testWidgets('가계부 화면도 앱으로 돌아오면 모인 거래 건수를 갱신한다', (tester) async {
    await pump(tester, const CashDetailScreen());
    expect(find.text('문자·알림 등록'), findsOneWidget);

    channel.items = [_collected];
    await resume(tester);
    expect(find.text('문자·알림 등록 · 확인할 거래 1건'), findsOneWidget);
  });

  testWidgets('지원하지 않는 기기에서는 자동 수집 카드를 숨긴다', (tester) async {
    BankNotificationService.debugSupported = false;
    await pump(tester, const TransactionInboxScreen());

    expect(find.text('금융 앱 알림 자동 수집'), findsNothing);
    expect(find.text('문자 붙여넣기'), findsOneWidget);
  });
}
