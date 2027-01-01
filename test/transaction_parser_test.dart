import 'package:flutter_test/flutter_test.dart';
import 'package:segye_world/services/transaction_parser.dart';

// 형식은 실제 알림 화면을 따르고, 이름·계좌번호·잔액은 지어낸 값입니다.
void main() {
  final receivedAt = DateTime(2026, 11, 20, 9);

  TransactionParseResult parse(String title, String body, {DateTime? at}) =>
      TransactionParser.parse(
          title: title, body: body, receivedAt: at ?? receivedAt);

  void expectParsed(TransactionParseResult result,
      TransactionDirection direction, int amount, DateTime time) {
    expect(result.status, TransactionParseStatus.parsed);
    expect(result.transaction!.direction, direction);
    expect(result.transaction!.amount, amount);
    expect(result.transaction!.time, time);
  }

  group('은행별 형식', () {
    test('NH스마트알림 입금', () {
      expectParsed(
          parse('NH스마트알림',
              '농협 입금25,000원 08/24 20:27 301-****-1234-** 홍길동 잔액130,000원'),
          TransactionDirection.income, 25000, DateTime(2026, 8, 24, 20, 27));
    });

    test('NH뱅킹 입금: 제목의 "입출금"을 출금으로 읽지 않는다', () {
      expectParsed(
          parse('입출금 알림',
              '농협 입금60,000원\n08/29 03:55 301-****-1234-** 홍길동 잔액 90,000원'),
          TransactionDirection.income, 60000, DateTime(2026, 8, 29, 3, 55));
    });

    test('카카오뱅크 출금', () {
      expectParsed(
          parse('입출금내역 안내',
              '홍*동(1234) 08/29 03:55\n출금 60,000원 홍길동\n잔액 1,200,000원'),
          TransactionDirection.expense, 60000, DateTime(2026, 8, 29, 3, 55));
    });

    test('신한 SOL: 이자 계산 기간을 거래 날짜로 읽지 않는다', () {
      expectParsed(
          parse('입금', '311원 03.18~06.16 입출금(0161)\n06.17 04:31'),
          TransactionDirection.income, 311, DateTime(2026, 6, 17, 4, 31));
    });

    test('신한 SOL: 잔액을 금액으로 읽지 않는다', () {
      expectParsed(
          parse('입금', '50,000원 홍길동 입출금(0161)\n10.19 18:17 잔액 730,000원'),
          TransactionDirection.income, 50000, DateTime(2026, 10, 19, 18, 17));
    });

    test('KB국민은행: 금액에 "원"이 없어도 읽는다', () {
      expectParsed(
          parse('입출금통지 안내',
              '홍길동님 11/15 20:27 123456-**-***789 김철수 FBS입금 30,000 잔액450,000'),
          TransactionDirection.income, 30000, DateTime(2026, 11, 15, 20, 27));
    });

    test('우리WON뱅킹 입금', () {
      expectParsed(
          parse('우리WON뱅킹 입출금알림',
              '[입금] 홍길동 40,000원 1002-***-***456계좌\n잔액 980,000원 10/04 18:30'),
          TransactionDirection.income, 40000, DateTime(2026, 10, 4, 18, 30));
    });
  });

  group('거래가 아닌 알림', () {
    test('계좌 확인용 1원 입금은 버린다', () {
      expect(
          parse('우리WON뱅킹 입출금알림',
                  '[입금] 신한 123 1원 1002-***-***456계좌\n잔액 980,000원 10/04 18:30')
              .status,
          TransactionParseStatus.ignored);
    });

    test('인증번호, 광고, 예정 안내는 버린다', () {
      for (final body in [
        '인증번호 123456을 입력해 주세요',
        '(광고) 지금 입금하면 5,000원 혜택',
        '11/25 카드대금 100,000원 출금 예정',
      ]) {
        expect(parse('안내', body).status, TransactionParseStatus.ignored);
      }
    });
  });

  group('읽지 못한 알림은 직접 입력으로 넘긴다', () {
    test('금액이 없거나, 방향이 둘이거나, 취소된 거래', () {
      for (final body in [
        '입금 08/24 20:27',
        '입금 301-1234-5678',
        '입금 10,000원 출금 10,000원',
        '출금취소 10,000원 08/24 20:27',
        '오늘의 걸음 수를 확인하세요',
      ]) {
        expect(parse('알림', body).status, TransactionParseStatus.unrecognized,
            reason: body);
      }
    });
  });

  group('거래 시각', () {
    test('새해에 도착한 지난해 거래는 지난해로 둔다', () {
      final result = parse('입금', '5,000원 12.31 23:59',
          at: DateTime(2027, 1, 1, 0, 1));
      expect(result.transaction!.time, DateTime(2026, 12, 31, 23, 59));
    });

    test('시각이 없거나 잘못되면 도착한 시각을 쓴다', () {
      expect(parse('입금', '5,000원').transaction!.time, receivedAt);
      expect(parse('입금', '5,000원 13/45 20:27').transaction!.time, receivedAt);
    });
  });

  test('같은 시각, 같은 금액의 출금과 입금은 내 계좌 이체로 의심한다', () {
    final out = parse('입출금내역 안내', '08/29 03:55\n출금 60,000원').transaction!;
    final into = parse('NH뱅킹', '농협 입금60,000원\n08/29 03:55').transaction!;
    final other = parse('NH뱅킹', '농협 입금50,000원\n08/29 03:55').transaction!;
    expect(TransactionParser.looksLikeOwnTransfer(out, into), isTrue);
    expect(TransactionParser.looksLikeOwnTransfer(out, other), isFalse);
    expect(TransactionParser.looksLikeOwnTransfer(out, out), isFalse);
  });

  test('금액과 방향이 같고 3분 이내면 같은 거래일 수 있다고 본다', () {
    ParsedTransaction at(int minute, {int amount = 12000, bool income = false}) =>
        ParsedTransaction(
          direction:
              income ? TransactionDirection.income : TransactionDirection.expense,
          amount: amount,
          time: DateTime(2026, 11, 15, 20, minute),
        );
    bool same(ParsedTransaction other) =>
        TransactionParser.looksLikeSameTransaction(at(10), other);

    expect(same(at(10)), isTrue);
    expect(same(at(13)), isTrue);
    expect(same(at(14)), isFalse);
    expect(same(at(10, amount: 12001)), isFalse);
    expect(same(at(10, income: true)), isFalse);
  });
}
