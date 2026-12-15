import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/provider/registration/presentation/utils/currency_utils.dart';

void main() {
  test('handles empty, zero, and small currency inputs safely', () {
    expect(numberToVietnameseText(''), '');
    expect(numberToVietnameseText('0'), '');
    expect(numberToVietnameseText('abc'), '');
    expect(numberToVietnameseText('500'), 'Năm trăm đồng');
    expect(numberToVietnameseText('150000'), 'Một trăm năm mươi ngàn đồng');
    expect(numberToVietnameseText('105000'), 'Một trăm lẻ năm ngàn đồng');
    expect(
      numberToVietnameseText('1005000'),
      'Một triệu không trăm lẻ năm ngàn đồng',
    );
  });

  test('formats billions and trillions without RangeError', () {
    expect(numberToVietnameseText('1000000000'), 'Một tỷ đồng');
    expect(
      numberToVietnameseText('1005000000'),
      'Một tỷ không trăm lẻ năm triệu đồng',
    );
    expect(
      numberToVietnameseText('1234567890'),
      'Một tỷ hai trăm ba mươi tư triệu năm trăm sáu mươi bảy ngàn tám trăm chín mươi đồng',
    );
    expect(numberToVietnameseText('1000000000000'), 'Một ngàn tỷ đồng');
  });
}
