import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/screen/cash/cash_detail__screen.dart';
import 'package:segye_world/screen/cash/cash_records_screen.dart';
import 'package:segye_world/screen/day/day_detail__screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 일정·카테고리·수입·지출 응답을 흉내 내고, 저장 요청의 본문을 남기는 가짜 서버.
class _FakeServer implements HttpClientAdapter {
  List<Map<String, Object?>> records = [];
  final scheduleDates = <String>[];
  final saved = <(String, String, Map<String, dynamic>)>[];
  bool failSchedules = false;

  /// 이 날짜에만 일정이 있습니다. null 이면 모든 날짜에 있습니다.
  String? scheduleDate;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (options.method != 'GET') {
      saved.add((options.method, path, options.data as Map<String, dynamic>));
      return _json({'data': records.isEmpty ? record() : records.first});
    }
    if (path == '/api/v1/categories') {
      return _json({
        'data': [
          {'id': 1, 'name': '식비', 'type': 'EXPENSE'},
          {'id': 2, 'name': '월급', 'type': 'INCOME'},
        ],
      });
    }
    if (path == '/api/v1/schedules') {
      final date = options.uri.queryParameters['date'];
      if (date == null) return _json({'data': <Object>[]});
      scheduleDates.add(date);
      if (failSchedules) return _json({'error': null}, 500);
      return _json({
        'data': [
          if (scheduleDate == null || scheduleDate == date) ...[
            _schedule(12, '저녁 약속', 18 * 60 + 30, 20 * 60, date),
            _schedule(11, '스터디', 14 * 60, 16 * 60, date),
          ],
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

  Map<String, Object> _schedule(int id, String title, int start, int end, String date) => {
        'id': id,
        'title': title,
        'date': date,
        'startMinute': start,
        'endMinute': end,
        'colorHex': '#5D688A',
      };

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> record({int? scheduleId, String? scheduleTitle, String? memo}) => {
      'id': 7,
      'categoryId': 1,
      'categoryName': '식비',
      'categoryType': 'EXPENSE',
      'sourceCategoryId': 2,
      'sourceCategoryName': '월급',
      'amount': 5000,
      'transactionTime': '2026-08-27T09:10:00',
      'scheduleId': scheduleId,
      'scheduleTitle': scheduleTitle,
      'memo': memo,
    };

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

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: screen));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> openAddDialog(WidgetTester tester) async {
    await pump(tester, const CashDetailScreen());
    await tapText(tester, '+ 수입·지출 추가');
  }

  /// 관련 일정 드롭다운을 열어 [to] 를 고릅니다.
  Future<void> chooseSchedule(WidgetTester tester, String from, String to) async {
    await tapText(tester, from);
    await tapText(tester, to);
  }

  Future<void> enterAmount(WidgetTester tester, String amount) =>
      tester.enterText(find.widgetWithText(TextField, '0'), amount);

  group('추가 팝업', () {
    testWidgets('일정을 고르면 시작 시각과 일정 id 로 저장한다', (tester) async {
      await openAddDialog(tester);
      expect(find.text('선택 안 함'), findsOneWidget);

      await tapText(tester, '선택 안 함');
      // 시작 시각 순으로 보입니다.
      expect(
        tester.getCenter(find.text('14:00–16:00 스터디').last).dy,
        lessThan(tester.getCenter(find.text('18:30–20:00 저녁 약속').last).dy),
      );
      await tapText(tester, '18:30–20:00 저녁 약속');
      expect(find.text('18:30'), findsOneWidget);

      await enterAmount(tester, '12000');
      await tapText(tester, '기록 저장하기');

      final (method, _, body) = server.saved.single;
      expect(method, 'POST');
      expect(body['scheduleId'], 12);
      expect(body['transactionTime'], endsWith('T18:30:00'));
    });

    testWidgets('일정을 고르지 않으면 일정 없이 저장한다', (tester) async {
      await openAddDialog(tester);
      await enterAmount(tester, '12000');
      await tapText(tester, '기록 저장하기');

      expect(server.saved.single.$3.containsKey('scheduleId'), isFalse);
    });

    testWidgets('직접 고른 시간은 일정을 골라도 바뀌지 않는다', (tester) async {
      await openAddDialog(tester);
      final before = tester
          .widget<Text>(find.descendant(
            of: find.ancestor(
              of: find.byIcon(Icons.access_time),
              matching: find.byType(Row),
            ).first,
            matching: find.byType(Text),
          ))
          .data!;
      await tester.tap(find.byIcon(Icons.access_time));
      await tester.pumpAndSettle();
      await tapText(tester, 'OK');

      await chooseSchedule(tester, '선택 안 함', '18:30–20:00 저녁 약속');
      expect(find.text(before), findsOneWidget);
    });

    testWidgets('날짜를 바꾸면 그 날짜의 일정을 다시 불러오고 선택을 푼다', (tester) async {
      await openAddDialog(tester);
      await chooseSchedule(tester, '선택 안 함', '14:00–16:00 스터디');

      final now = DateTime.now();
      final day = now.day == 15 ? 16 : 15;
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-$day';
      server.scheduleDate = 'none';
      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();
      await tapText(tester, '$day');
      await tapText(tester, 'OK');

      expect(server.scheduleDates.last, date);
      expect(find.text('선택 안 함'), findsOneWidget);
      expect(find.text('이 날짜에 등록된 일정이 없습니다.'), findsOneWidget);
    });

    testWidgets('일정을 불러오지 못하면 다시 시도할 수 있다', (tester) async {
      server.failSchedules = true;
      await openAddDialog(tester);
      expect(find.text('일정을 불러오지 못했습니다.'), findsOneWidget);

      server.failSchedules = false;
      await tapText(tester, '다시 시도');
      expect(find.text('일정을 불러오지 못했습니다.'), findsNothing);
      await chooseSchedule(tester, '선택 안 함', '14:00–16:00 스터디');
      expect(find.text('14:00'), findsOneWidget);
    });
  });

  group('전체 보기에서 수정', () {
    Future<void> openEditDialog(WidgetTester tester) async {
      await pump(tester, const CashRecordsScreen());
      await tapText(tester, '식비');
      await tapText(tester, '수정');
    }

    testWidgets('목록과 상세에 연결된 일정 이름이 보인다', (tester) async {
      server.records = [record(scheduleId: 11, scheduleTitle: '스터디')];
      await pump(tester, const CashRecordsScreen());
      expect(find.text('스터디'), findsOneWidget);

      await tapText(tester, '식비');
      expect(find.text('관련 일정'), findsOneWidget);
    });

    testWidgets('일정을 바꿔도 저장된 시각은 유지한다', (tester) async {
      server.records = [record(scheduleId: 11, scheduleTitle: '스터디', memo: '커피')];
      await openEditDialog(tester);
      await chooseSchedule(tester, '14:00–16:00 스터디', '18:30–20:00 저녁 약속');
      await tapText(tester, '수정 저장하기');

      final (method, path, body) = server.saved.single;
      expect(method, 'PUT');
      expect(path, '/api/v1/account-records/7');
      expect(body, {
        'amount': 5000,
        'categoryId': 1,
        'scheduleId': 12,
        'sourceCategoryId': 2,
        'transactionTime': '2026-08-27T09:10:00',
        'memo': '커피',
      });
    });

    testWidgets('선택 안 함을 고르면 일정 연결을 해제한다', (tester) async {
      server.records = [record(scheduleId: 11, scheduleTitle: '스터디')];
      await openEditDialog(tester);
      await chooseSchedule(tester, '14:00–16:00 스터디', '선택 안 함');
      await tapText(tester, '수정 저장하기');

      final body = server.saved.single.$3;
      expect(body.containsKey('scheduleId'), isTrue);
      expect(body['scheduleId'], isNull);
    });

    testWidgets('일정을 불러오지 못해도 기존 연결이 풀리지 않는다', (tester) async {
      server
        ..failSchedules = true
        ..records = [record(scheduleId: 11, scheduleTitle: '스터디')];
      await openEditDialog(tester);
      await tapText(tester, '수정 저장하기');

      expect(server.saved.single.$3['scheduleId'], 11);
    });
  });

  group('일정 상세 수입·지출 패널', () {
    Future<void> openPanel(WidgetTester tester) async {
      await pump(tester, DayDetailScreen(selectedDate: DateTime(2026, 8, 27)));
      await tapText(tester, '수입 · 지출');
    }

    testWidgets('보고 있는 날짜의 기존 일정을 골라 추가한다', (tester) async {
      await openPanel(tester);
      await tapText(tester, '수입·지출 추가');
      expect(server.scheduleDates.last, '2026-08-27');

      await chooseSchedule(tester, '선택 안 함', '14:00–16:00 스터디');
      await enterAmount(tester, '3000');
      await tapText(tester, '기록 저장하기');

      final (method, path, body) = server.saved.single;
      expect((method, path), ('POST', '/api/v1/account-records'));
      expect(body['scheduleId'], 11);
      expect(body['transactionTime'], '2026-08-27T14:00:00');
    });

    testWidgets('내역에 일정 이름이 보이고 누르면 수정할 수 있다', (tester) async {
      server.records = [record(scheduleId: 11, scheduleTitle: '스터디', memo: '커피')];
      await openPanel(tester);
      expect(find.text('지출 · 스터디 · 커피'), findsOneWidget);

      await tapText(tester, '지출 · 스터디 · 커피');
      await chooseSchedule(tester, '14:00–16:00 스터디', '선택 안 함');
      await tapText(tester, '수정 저장하기');
      expect(server.saved.single.$1, 'PUT');
      expect(server.saved.single.$3['scheduleId'], isNull);
    });
  });
}
