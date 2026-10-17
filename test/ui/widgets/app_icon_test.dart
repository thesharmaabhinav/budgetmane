import 'package:budgetmane/ui/theme/app_tokens.dart';
import 'package:budgetmane/ui/widgets/app_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

void main() {
  Future<Icon> pumpIcon(
    WidgetTester tester, {
    required bool active,
    required AppIconSize size,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: AppIcon(
            PhosphorIconsRegular.house,
            PhosphorIconsFill.house,
            active: active,
            size: size,
            color: const Color(0xFF123456),
            semanticLabel: 'home',
          ),
        ),
      ),
    );
    return tester.widget<Icon>(find.byType(Icon));
  }

  for (final size in AppIconSize.values) {
    for (final active in [false, true]) {
      testWidgets('${size.value}dp, active: $active', (tester) async {
        final icon = await pumpIcon(tester, active: active, size: size);
        expect(
          icon.icon,
          active ? PhosphorIconsFill.house : PhosphorIconsRegular.house,
        );
        expect(
          icon.icon!.fontFamily,
          active ? 'PhosphorFill' : 'PhosphorRegular',
        );
        expect(icon.icon!.fontPackage, 'phosphoricons_flutter');
        expect(icon.size, size.value);
        expect(icon.color, const Color(0xFF123456));
        expect(icon.semanticLabel, 'home');
        expect(tester.getSize(find.byType(Icon)), Size.square(size.value));
      });
    }
  }
}
