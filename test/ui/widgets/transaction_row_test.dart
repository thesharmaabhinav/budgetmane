import 'package:budgetmane/domain/ledger/model/transaction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_direction.dart';
import 'package:budgetmane/domain/ledger/model/transaction_origin.dart';
import 'package:budgetmane/domain/ledger/model/transaction_status.dart';
import 'package:budgetmane/domain/money/model/money.dart';
import 'package:budgetmane/l10n/app_localizations.dart';
import 'package:budgetmane/ui/theme/app_theme.dart';
import 'package:budgetmane/ui/theme/category_palette.dart';
import 'package:budgetmane/ui/widgets/transaction_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('an unknown category draws the fallback dot and the date alone', (
    tester,
  ) async {
    final transaction = Transaction(
      id: 'a',
      direction: TransactionDirection.debit,
      amount: Money(45000, 'INR'),
      merchant: 'Swiggy',
      categoryId: 'gone',
      occurredAt: 0,
      createdAt: 0,
      origin: TransactionOrigin.manual,
      status: TransactionStatus.manual,
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AppTheme.light,
        home: Material(
          child: TransactionTile(
            transaction: transaction,
            localDate: DateTime.utc(2026, 10, 18, 14, 35),
            category: null,
          ),
        ),
      ),
    );

    final dot = tester.widget<DecoratedBox>(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    expect(
      (dot.decoration as BoxDecoration).color,
      CategoryPalette.resolve(CategoryPalette.fallbackToken).light,
    );
    expect(find.text('Oct 18, 2026'), findsOneWidget);
  });
}
