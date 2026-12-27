import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/api/api_client.dart';
import 'package:segye_world/screen/day/day_detail__screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 겹치는 두 일정(아침 회의·스터디)과 겹치지 않는 일정들을 내려 주는 가짜 서버.
class _ScheduleAdapter implements HttpClientAdapter {
  /// 기본 일정 대신 내려 줄 일정.
  final List<Map<String, Object>>? schedules;

  _ScheduleAdapter([this.schedules]);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = options.path.startsWith('/api/v1/schedules')
        ? schedules ?? [
            _schedule(1, '아침 회의', 9 * 60, 11 * 60),
            _schedule(2, '스터디', 10 * 60, 12 * 60),
            _schedule(3, '점심', 13 * 60, 14 * 60),
            _schedule(4, '통화', 14 * 60 + 30, 14 * 60 + 40),
            _schedule(5, '산책', 16 * 60, 16 * 60 + 30),
            _schedule(6, '독서', 16 * 60 + 30, 17 * 60),
            _schedule(7, '운동', 11 * 60 + 30, 12 * 60 + 30),
          ]
        : <Object>[];
    return ResponseBody.fromString(
      jsonEncode({'data': data}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  static Map<String, Object> _schedule(int id, String title, int start, int end) => {
        'id': id,
        'title': title,
        'date': '2026-08-27',
        'startMinute': start,
        'endMinute': end,
        'colorHex': '#5D688A',
      };

  @override
  void close({bool force = false}) {}
}

void main() {
  final dio = ApiClient.instance.dio;
  late HttpClientAdapter originalAdapter;
  late List<Interceptor> originalInterceptors;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    originalAdapter = dio.httpClientAdapter;
    dio.httpClientAdapter = _ScheduleAdapter();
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
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details
          .exceptionAsString()
          .contains('ListTile background color or ink splashes')) {
        return;
      }
      originalOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = originalOnError);

    await tester.pumpWidget(
      MaterialApp(home: DayDetailScreen(selectedDate: DateTime(2026, 8, 27))),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpExpandedTimeline(WidgetTester tester) async {
    await pumpScreen(tester);

    // 타임라인을 펼치고 9시 근처가 보이게 내립니다.
    await tester.dragFrom(const Offset(20, 300), const Offset(600, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(200, 400), const Offset(0, -200));
    await tester.pumpAndSettle();
  }

  /// 펼친 타임라인에서 [hour] 칸의 세로 가운데.
  double rowCenter(WidgetTester tester, String hour) =>
      tester.getCenter(find.text(hour).first).dy;

  testWidgets('펼친 타임라인에서 겹치는 시간 칸은 일정이 위아래로 나뉜다', (tester) async {
    await pumpExpandedTimeline(tester);

    // '아침 회의'는 시작하는 9시 칸과, '스터디'와 겹치는 10시 칸에 적힙니다.
    expect(find.text('아침 회의'), findsNWidgets(2));
    final meeting = tester.getCenter(find.text('아침 회의').at(1));
    final study = tester.getCenter(find.text('스터디').first);
    final center = rowCenter(tester, '10:00');

    // 먼저 시작한 일정이 위, 나중에 시작한 일정이 아래입니다.
    expect(meeting.dy, inExclusiveRange(center - 14, center));
    expect(study.dy, inExclusiveRange(center, center + 14));
    // 좌우로는 나누지 않으므로 왼쪽 시작 위치가 같습니다.
    expect(
      tester.getTopLeft(find.text('스터디').first).dx,
      tester.getTopLeft(find.text('아침 회의').at(1)).dx,
    );
  });

  /// [title] 이 적힌 왼쪽 위치. 제목은 일정이 칠해진 자리의 왼쪽 끝에 적힙니다.
  double titleLeft(WidgetTester tester, String title) =>
      tester.getTopLeft(find.text(title).first).dx;

  testWidgets('한 시간은 왼쪽에서 오른쪽으로 흐르고 분만큼 세로로 끊긴다', (tester) async {
    await pumpExpandedTimeline(tester);

    // 16:00 산책과 16:30 독서는 같은 높이에서 좌우로 이어집니다.
    final walk = tester.getRect(find.text('산책'));
    final reading = tester.getRect(find.text('독서'));
    expect(walk.center.dy, moreOrLessEquals(reading.center.dy));
    expect(walk.right, lessThanOrEqualTo(reading.left));

    // 정각에 시작하는 일정은 같은 자리에서, 30분에 시작하는 일정은 같은 가운데에서 시작합니다.
    expect(titleLeft(tester, '산책'), titleLeft(tester, '점심'));
    expect(
      titleLeft(tester, '독서'),
      moreOrLessEquals(titleLeft(tester, '통화')),
    );
    expect(titleLeft(tester, '통화'), greaterThan(titleLeft(tester, '점심')));
  });

  testWidgets('시간이 일부만 겹치면 겹치는 구간만 위아래로 쌓인다', (tester) async {
    await pumpExpandedTimeline(tester);

    final fills = tester
        .widgetList<Positioned>(find.descendant(
          of: find.ancestor(
            of: find.text('운동'),
            matching: find.byType(LayoutBuilder),
          ).first,
          matching: find.byWidgetPredicate(
              (w) => w is Positioned && w.child is DecoratedBox),
        ))
        .toList();

    // 11:00~11:30 스터디 전체 높이, 11:30~12:00 스터디(위)·운동(아래).
    expect(fills, hasLength(3));
    expect(fills[0].height, 28);
    expect(fills[1].height, 14);
    expect(fills[2].height, 14);
    expect(fills[0].left, 0);
    expect(fills[1].left, fills[0].width);
    expect(fills[2].left, fills[0].width);
    expect(fills[1].top, 0);
    expect(fills[2].top, 14);
  });

  testWidgets('겹친 일정이 교체돼도 먼저 시작한 일정이 위에 있다', (tester) async {
    dio.httpClientAdapter = _ScheduleAdapter([
      _ScheduleAdapter._schedule(1, '첫째', 10 * 60, 10 * 60 + 20),
      _ScheduleAdapter._schedule(2, '둘째', 10 * 60 + 10, 11 * 60),
      _ScheduleAdapter._schedule(3, '셋째', 10 * 60 + 20, 11 * 60),
    ]);
    await pumpExpandedTimeline(tester);

    // 10:20 에 '첫째'가 끝나고 '셋째'가 시작해도, 먼저 시작한 '둘째'가 위입니다.
    final second = tester.getRect(find.text('둘째'));
    final third = tester.getRect(find.text('셋째'));
    expect(second.left, moreOrLessEquals(third.left));
    expect(second.bottom, lessThanOrEqualTo(third.top));
  });

  testWidgets('접힌 레일에서 일정은 알약 모양이고 겹치면 폭을 나눈다', (tester) async {
    await pumpScreen(tester);

    final pills = find.byWidgetPredicate((widget) {
      if (widget is! DecoratedBox) return false;
      final decoration = widget.decoration;
      return decoration is ShapeDecoration && decoration.shape is StadiumBorder;
    });
    expect(pills, findsNWidgets(7));

    // 시작 시각 순서대로 그려집니다.
    final meeting = tester.getRect(pills.at(0));
    final study = tester.getRect(pills.at(1));
    final lunch = tester.getRect(pills.at(3));

    expect(study.left, greaterThanOrEqualTo(meeting.right));
    expect(study.width, moreOrLessEquals(meeting.width));
    // 겹치는 시간대는 위아래로도 겹쳐 보입니다.
    expect(study.top, lessThan(meeting.bottom));
    // 혼자인 일정은 레일 전체 폭을 씁니다.
    expect(lunch.left, meeting.left);
    expect(lunch.right, study.right);
  });

  /// 편집 중인 일정에만 나오는 삭제 버튼 옆의 제목으로, 어떤 일정이 편집 중인지 확인합니다.
  void expectEditing(String title) {
    final deleteButton = find.byTooltip('일정 삭제');
    expect(deleteButton, findsOneWidget);
    final header = find.ancestor(of: deleteButton, matching: find.byType(Row)).first;
    expect(
      find.descendant(of: header, matching: find.textContaining(title)),
      findsOneWidget,
    );
  }

  testWidgets('겹친 일정을 길게 누르면 누른 쪽 일정이 편집된다', (tester) async {
    await pumpExpandedTimeline(tester);

    // 10시 칸에는 두 일정이 위아래로 있고, '스터디'가 아래쪽입니다.
    await tester.longPressAt(tester.getCenter(find.text('스터디').first));
    await tester.pumpAndSettle();
    expectEditing('스터디');
  });

  testWidgets('겹친 칸의 위쪽을 길게 누르면 위쪽 일정이 편집된다', (tester) async {
    await pumpExpandedTimeline(tester);

    await tester.longPressAt(
      tester.getCenter(find.text('10:00').first) - const Offset(0, 8),
    );
    await tester.pumpAndSettle();
    expectEditing('아침 회의');
  });

  testWidgets('좌우로 이어진 일정은 누른 쪽 일정이 편집된다', (tester) async {
    // 목록 아래쪽에 있는 독서의 편집 화면까지 보이도록 화면을 길게 잡습니다.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpExpandedTimeline(tester);

    // 같은 높이에서 오른쪽 절반을 누르면 16:30 에 시작하는 독서입니다.
    await tester.longPressAt(tester.getCenter(find.text('독서')));
    await tester.pumpAndSettle();
    expectEditing('독서');
  });

  testWidgets('짧은 일정은 칸의 칠해지지 않은 곳을 길게 눌러도 편집된다', (tester) async {
    await pumpExpandedTimeline(tester);

    // 14:30~14:40 일정이므로 14시 칸의 왼쪽은 비어 있습니다.
    await tester.longPressAt(tester.getCenter(find.text('14:00').first));
    await tester.pumpAndSettle();
    expectEditing('통화');
  });
}
