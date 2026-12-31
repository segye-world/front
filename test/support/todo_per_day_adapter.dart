import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// 날짜마다 끝내지 못한 할 일을 하나씩 돌려줍니다.
/// [startMinute] 을 주면 그 시각에 시작하는 일정도 날마다 하나씩 돌려줍니다.
class TodoPerDayAdapter implements HttpClientAdapter {
  TodoPerDayAdapter({this.startMinute});

  final int? startMinute;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final date = options.uri.queryParameters['date'];
    final data = [
      if (options.path.contains('/todos'))
        {
          'id': 1,
          'scheduleId': 1,
          'label': '할 일',
          'isDone': false,
          'date': date,
        },
      if (options.path.contains('/schedules') && startMinute != null)
        {
          'id': 1,
          'title': '일정',
          'date': date,
          'startMinute': startMinute,
          'endMinute': startMinute! + 60,
          'colorHex': '#F7A5A5',
        },
    ];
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
