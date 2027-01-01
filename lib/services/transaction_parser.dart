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
