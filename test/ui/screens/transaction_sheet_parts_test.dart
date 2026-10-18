import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/ui/screens/transaction_sheet/transaction_sheet_parts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('moneyInputText is exact, drops a zero fraction and pads the rest', () {
    expect(moneyInputText(Money(45000, 'INR')), '450');
    expect(moneyInputText(Money(83105, 'INR')), '831.05');
    expect(moneyInputText(Money(83150, 'INR')), '831.50');
    expect(moneyInputText(Money(5, 'INR')), '0.05');
    expect(moneyInputText(Money(1200, 'JPY')), '1200');
    expect(moneyInputText(Money(12345, 'BHD')), '12.345');
  });
}
