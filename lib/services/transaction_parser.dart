/// 은행 앱 알림이나 문자에서 거래 한 건을 읽어 냅니다.
///
/// 원문에는 잔액과 계좌번호가 들어 있으므로 결과에 담지 않고, 로그로도 남기지 않습니다.
enum TransactionDirection { income, expense }

enum TransactionParseStatus {
  /// 금액과 수입/지출을 읽었습니다.
  parsed,

  /// 거래가 아니므로 버립니다. (인증번호, 1원 인증, 광고, 예정 안내)
  ignored,

  /// 읽지 못했습니다. 사용자가 직접 입력하게 합니다.
  unrecognized,
}

class ParsedTransaction {
  final TransactionDirection direction;
  final int amount;
  final DateTime time;

  const ParsedTransaction({
    required this.direction,
    required this.amount,
    required this.time,
  });

  @override
  bool operator ==(Object other) =>
      other is ParsedTransaction &&
      other.direction == direction &&
      other.amount == amount &&
      other.time == time;

  @override
  int get hashCode => Object.hash(direction, amount, time);
}

class TransactionParseResult {
  final TransactionParseStatus status;
  final ParsedTransaction? transaction;

  const TransactionParseResult.parsed(ParsedTransaction this.transaction)
      : status = TransactionParseStatus.parsed;
  const TransactionParseResult.ignored()
      : status = TransactionParseStatus.ignored,
        transaction = null;
  const TransactionParseResult.unrecognized()
      : status = TransactionParseStatus.unrecognized,
        transaction = null;
}

class TransactionParser {
  static const _number = r'(\d{1,3}(?:,\d{3})+|\d+)';

  static final _notTransaction =
      RegExp(r'인증번호|\(광고\)|예정|거절|실패|한도\s*초과');
  static final _cancelled = RegExp(r'취소');
  // 이번 거래 금액이 아닌 계좌 잔액과 카드 누적 이용 금액.
  static final _balance = RegExp(r'(?:잔액|누적(?:\s*(?:이용)?\s*금액)?)\s*[\d,]*\s*원?');

  // "입출금 알림" 같은 제목의 "출금"은 거래 방향이 아닙니다.
  static final _direction = RegExp(r'입금|(?<!입)출금');

  // 카드·간편결제 알림에는 입금·출금이 없으므로 이 말로 지출임을 압니다.
  static final _payment = RegExp(r'승인|결제');

  static final _amountAfterDirection =
      RegExp('(?:입금|(?<!입)출금)\\]?\\s*$_number\\s*원');
  static final _amountWithWon = RegExp('(?<![\\d,])$_number\\s*원');
  // 국민은행처럼 "원" 없이 "입금 50,000"으로 오는 경우. 날짜와 계좌번호는 제외합니다.
  static final _bareAmountAfterDirection =
      RegExp('(?:입금|(?<!입)출금)\\]?\\s*$_number(?=\\s|\$)');

  static final _dateTime =
      RegExp(r'(?<!\d)(?:(\d{4})[./])?(\d{1,2})[./](\d{1,2})\s+(\d{1,2}):(\d{2})');

  /// [receivedAt]은 알림이 도착한 시각입니다. 원문에 없는 연도를 정하는 데 씁니다.
  static TransactionParseResult parse({
    required String title,
    required String body,
    required DateTime receivedAt,
  }) {
    final text = '$title\n$body'.replaceAll(_balance, ' ');
    if (_notTransaction.hasMatch(text)) {
      return const TransactionParseResult.ignored();
    }
    // 취소를 새 거래로 등록하면 두 번 계산되므로 사용자에게 맡깁니다.
    if (_cancelled.hasMatch(text)) {
      return const TransactionParseResult.unrecognized();
    }

    final directions = _direction.allMatches(text).map((m) => m[0]).toSet();
    final amountMatch = _amountAfterDirection.firstMatch(text) ??
        _amountWithWon.firstMatch(text) ??
        _bareAmountAfterDirection.firstMatch(text);
    final amount = int.tryParse(amountMatch?[1]?.replaceAll(',', '') ?? '');
    if (directions.isEmpty && _payment.hasMatch(text)) directions.add('출금');
    if (directions.length != 1 || amount == null || amount <= 0) {
      return const TransactionParseResult.unrecognized();
    }

    final direction = directions.single == '입금'
        ? TransactionDirection.income
        : TransactionDirection.expense;
    if (direction == TransactionDirection.income && amount == 1) {
      return const TransactionParseResult.ignored(); // 계좌 확인용 1원 입금
    }

    return TransactionParseResult.parsed(ParsedTransaction(
      direction: direction,
      amount: amount,
      time: _timeOf(text, receivedAt),
    ));
  }

  /// 내 계좌끼리 옮긴 돈으로 보이는지 확인합니다. 확정하지 않고 확인 화면에서 물어볼 때 씁니다.
  static bool looksLikeOwnTransfer(ParsedTransaction a, ParsedTransaction b) =>
      a.direction != b.direction &&
      a.amount == b.amount &&
      a.time.difference(b.time).abs() <= const Duration(minutes: 3);

  /// 카드 승인과 계좌 출금처럼 한 거래를 두 앱이 알린 것으로 보이는지 확인합니다. 확정하지 않습니다.
  static bool looksLikeSameTransaction(ParsedTransaction a, ParsedTransaction b) =>
      a.direction == b.direction &&
      a.amount == b.amount &&
      a.time.difference(b.time).abs() <= const Duration(minutes: 3);

  static DateTime _timeOf(String text, DateTime receivedAt) {
    final match = _dateTime.firstMatch(text);
    if (match == null) return receivedAt;

    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final hour = int.parse(match[4]!);
    final minute = int.parse(match[5]!);
    final writtenYear = match[1] == null ? null : int.parse(match[1]!);

    var time = DateTime(writtenYear ?? receivedAt.year, month, day, hour, minute);
    // 12월 31일 거래의 알림이 1월 1일에 도착하면 지난해 거래입니다.
    if (writtenYear == null &&
        time.isAfter(receivedAt.add(const Duration(days: 1)))) {
      time = DateTime(receivedAt.year - 1, month, day, hour, minute);
    }
    final valid = time.month == month && time.day == day &&
        time.hour == hour && time.minute == minute;
    return valid ? time : receivedAt;
  }
}
