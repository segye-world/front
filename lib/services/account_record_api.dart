import 'dart:convert';
import 'api_client.dart';
import '../models/account_record_model.dart';

class AccountRecordApi {
  // 친구 백엔드: GET /api/v1/account-records?from=YYYY-MM-DD&to=YYYY-MM-DD
  static Future<List<AccountRecordModel>> fetchByDate(String date) =>
      fetchByDateRange(date, date);

  static Future<List<AccountRecordModel>> fetchByDateRange(
          String from, String to) =>
      _fetch('/api/v1/account-records?from=$from&to=$to');

  /// 한 달(1일~말일)의 내역을 거래 시각 순으로 불러옵니다.
  static Future<List<AccountRecordModel>> fetchMonthly({
    required int year,
    required int month,
  }) =>
      _fetch('/api/v1/account-records/monthly?year=$year&month=$month');

  static Future<List<AccountRecordModel>> _fetch(String path) async {
    final response = await ApiClient.get(path);
    if (response.statusCode != 200) throw Exception('가계부 조회 실패');
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final List<dynamic> data = body['data'] as List<dynamic>;
    return data
        .map((e) => AccountRecordModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  // 요청 형식: { categoryId, sourceCategoryId, amount, transactionTime, scheduleId, memo }
  // amount: 항상 양수 전송 (categoryType으로 수입/지출 구분)
  // sourceCategoryId: 지출이 빠져나간 수입원(=지출 수단) 카테고리 id. 지출에만 필요하다.
  // importKey: 같은 등록 요청인지 서버가 구분하는 값. 같은 값으로 다시 보내면 한 번만 저장된다.
  static Future<AccountRecordModel> create({
    required int amount,
    required int categoryId,
    int? scheduleId,
    int? sourceCategoryId,
    required DateTime transactionTime,
    String? memo,
    String? importKey,
  }) async {
    final response = await ApiClient.post('/api/v1/account-records', {
      'categoryId': categoryId,
      'amount': amount,
      if (sourceCategoryId != null) 'sourceCategoryId': sourceCategoryId,
      'transactionTime': _isoLocal(transactionTime),
      if (scheduleId != null) 'scheduleId': scheduleId,
      if (memo != null && memo.isNotEmpty) 'memo': memo,
      if (importKey != null) 'importKey': importKey,
    });
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('가계부 기록 생성 실패');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return AccountRecordModel.fromJson(body['data'] as Map<String, dynamic>);
  }

  // 서버는 받은 값으로 기록 전체를 바꾼다. 빠진 값은 null 로 저장되므로 모든 값을 항상 보낸다.
  // scheduleId 가 null 이면 일정 연결을, sourceCategoryId 가 null 이면 지출 수단 연결을 해제한다.
  static Future<AccountRecordModel> update({
    required int id,
    required int amount,
    required int categoryId,
    required int? scheduleId,
    required int? sourceCategoryId,
    required DateTime transactionTime,
    required String? memo,
  }) async {
    final reqBody = <String, dynamic>{
      'amount': amount,
      'categoryId': categoryId,
      'scheduleId': scheduleId,
      'sourceCategoryId': sourceCategoryId,
      'transactionTime': _isoLocal(transactionTime),
      'memo': memo,
    };
    final response = await ApiClient.put('/api/v1/account-records/$id', reqBody);
    if (response.statusCode != 200) throw Exception('가계부 기록 수정 실패');
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return AccountRecordModel.fromJson(body['data'] as Map<String, dynamic>);
  }

  static Future<void> delete(int id) async {
    final response = await ApiClient.delete('/api/v1/account-records/$id');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception('가계부 기록 삭제 실패');
    }
  }
}

/// 백엔드 LocalDateTime 형식(yyyy-MM-ddTHH:mm:ss)에 맞춰 타임존 없이 직렬화합니다.
String _isoLocal(DateTime dt) {
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${pad(dt.month)}-${pad(dt.day)}'
      'T${pad(dt.hour)}:${pad(dt.minute)}:${pad(dt.second)}';
}
