import 'package:allcheck_ui/allcheck_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('dates and phones use the same validation on the next line', () {
    expect(
      BusinessDocumentFields.parse(
        '개업일자:\n2020년 1월 5일\n대표번호:\n02-1234-5678',
      ).values,
      {'openedOn': '20200105', 'companyPhone': '0212345678'},
    );
    for (final separator in [' ', '\n']) {
      expect(
        BusinessDocumentFields.parse(
          '개업일자:${separator}2020년 2월 30일\n대표번호:${separator}1588-1234',
        ).values,
        isEmpty,
      );
    }
  });
  test('normalizes one company phone number without its extension', () {
    for (final value in [
      '0212345678',
      '(02) 1234-5678',
      '02 1234 5678',
      '02‑1234–5678',
      '02-1234-5678 (123)',
      '02-1234-5678 내선 123',
    ]) {
      expect(
        BusinessDocumentFields.parse('대표번호: $value').values,
        {'companyPhone': '0212345678'},
        reason: value,
      );
    }
  });
  test('skips a company phone field containing multiple numbers', () {
    for (final value in [
      '02-1234-5678 02-9876-5432',
      '02-1234-5678 / 02-9876-5432',
      '02-1234-5678 (0298765432)',
      '0212345678 0298765432',
    ]) {
      expect(
        BusinessDocumentFields.parse('대표번호: $value').values,
        isEmpty,
        reason: value,
      );
    }
  });
  test('business document fields tolerate spaced labels and shared lines', () {
    final fields = BusinessDocumentFields.parse('''
사업자등록증
등록번호 : 123-45-67890
상 호 : 테스트 설비
성 명 : 김기사
사업장 소재지 : 서울특별시 중구 테스트로 10
사업의 종류 : 업 태 : 서비스업 종 목 : 배관 수리
개업연월일 : 2020년 01월 01일
회사 대표전화번호 : 02-1234-5678
상세 주소 : 3층 301호
''').values;
    expect(fields, {
      'businessNumber': '123-45-67890',
      'company': '테스트 설비',
      'owner': '김기사',
      'companyAddress': '서울특별시 중구 테스트로 10',
      'businessType': '서비스업',
      'businessItem': '배관 수리',
      'openedOn': '20200101',
      'companyPhone': '0212345678',
      'companyAddressDetail': '3층 301호',
    });
  });
  test('extracts a floor and unit at the end of a business address', () {
    expect(
      BusinessDocumentFields.parse('사업장 소재지: 서울시 중구 테스트로 10, 3층 301호').values,
      {'companyAddress': '서울시 중구 테스트로 10', 'companyAddressDetail': '3층 301호'},
    );
  });
  test(
    'multi-line label values are suggestions, unrelated dates are not numbers',
    () {
      final fields = BusinessDocumentFields.parse('''
상호(법인명) :
테스트 주식회사
대표자명 : 이기사
등록 번호 : 123 45 67890
생년월일 : 900101
''').values;
      expect(fields['company'], '테스트 주식회사');
      expect(fields['owner'], '이기사');
      expect(fields['businessNumber'], '123-45-67890');
      expect(BusinessDocumentFields.parse('개업연월일 2020112511').values, isEmpty);
    },
  );
  test(
    'missing fields remain missing for manual input, no invented contact data',
    () {
      final fields = BusinessDocumentFields.parse(
        '사업자등록증\n123-45-67890',
      ).values;
      expect(fields, {'businessNumber': '123-45-67890'});
      expect(fields.containsKey('companyPhone'), false);
      expect(fields.containsKey('taxEmail'), false);
      expect(BusinessDocumentFields.parse('').values, isEmpty);
    },
  );
}
