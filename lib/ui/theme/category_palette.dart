import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// One category color as a light/dark pair. AMOLED uses the dark value.
@immutable
class CategoryColor {
  const CategoryColor(this.light, this.dark);

  /// Reaches at least 3:1 on every light surface.
  final Color light;

  /// Used by the dark and AMOLED themes.
  final Color dark;

  /// The value for a theme of [brightness].
  Color resolve(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  @override
  bool operator ==(Object other) =>
      other is CategoryColor && other.light == light && other.dark == dark;

  @override
  int get hashCode => Object.hash(light, dark);
}

/// Category colors: Kharcha's eight seed hues and the extra swatches that
/// user-added categories pick from.
abstract final class CategoryPalette {
  /// DESIGN.md `cat-*` tokens, keyed by Kharcha's eight seed slugs. The
  /// seeded Investments category uses the `cat-emerald` extra swatch.
  static const Map<String, CategoryColor> seed = {
    'food': CategoryColor(Color(0xFFE05C13), Color(0xFFF08A52)),
    'groceries': CategoryColor(Color(0xFF57943F), Color(0xFF84C06C)),
    'travel': CategoryColor(Color(0xFF2E8BCA), Color(0xFF6FB1DE)),
    'bills': CategoryColor(Color(0xFF9674C7), Color(0xFFB39AD6)),
    'shopping': CategoryColor(Color(0xFFE34D88), Color(0xFFEC86AE)),
    'health': CategoryColor(Color(0xFF2C9486), Color(0xFF5FCFC0)),
    'entertainment': CategoryColor(Color(0xFFA2811C), Color(0xFFE2C056)),
    'transfers': CategoryColor(Color(0xFF8B8471), Color(0xFFA9A495)),
  };

  /// The eight extra swatches from the Story 1.5 spec, in this order:
  /// rose, amber, olive, emerald, cyan, indigo, plum, slate.
  static const List<CategoryColor> extraSwatches = [
    CategoryColor(Color(0xFFD2404C), Color(0xFFF07A82)), // rose
    CategoryColor(Color(0xFFB26A2E), Color(0xFFE0A06A)), // amber
    CategoryColor(Color(0xFF7C8A1E), Color(0xFFBCCB5A)), // olive
    CategoryColor(Color(0xFF2E9466), Color(0xFF6FD3A2)), // emerald
    CategoryColor(Color(0xFF1B8FA8), Color(0xFF5CC8DE)), // cyan
    CategoryColor(Color(0xFF5B6CD1), Color(0xFF98A4EC)), // indigo
    CategoryColor(Color(0xFFB054B8), Color(0xFFD894DD)), // plum
    CategoryColor(Color(0xFF6E7F8E), Color(0xFFA3B1BD)), // slate
  ];

  /// The `colorToken` names of [extraSwatches], in order.
  static const List<String> extraNames = [
    'rose',
    'amber',
    'olive',
    'emerald',
    'cyan',
    'indigo',
    'plum',
    'slate',
  ];

  /// The `transfers` token, used for an unknown one.
  static const String fallbackToken = 'cat-transfers';

  /// Every `colorToken` a category can pick, in picker order: the eight
  /// seed colors, then the extra swatches.
  static const List<String> tokens = [
    'cat-food',
    'cat-groceries',
    'cat-travel',
    'cat-bills',
    'cat-shopping',
    'cat-health',
    'cat-entertainment',
    'cat-transfers',
    'cat-rose',
    'cat-amber',
    'cat-olive',
    'cat-emerald',
    'cat-cyan',
    'cat-indigo',
    'cat-plum',
    'cat-slate',
  ];

  /// The token [resolve] actually renders for [colorToken].
  static String effectiveToken(String colorToken) =>
      _lookup(colorToken) == null ? fallbackToken : colorToken;

  /// The color for [colorToken] (`cat-<name>`), or the `transfers` color
  /// when it is unknown.
  static CategoryColor resolve(String colorToken) =>
      _lookup(colorToken) ?? seed['transfers']!;

  static CategoryColor? _lookup(String colorToken) {
    const prefix = 'cat-';
    if (!colorToken.startsWith(prefix)) return null;
    final name = colorToken.substring(prefix.length);
    final extra = extraNames.indexOf(name);
    return seed[name] ?? (extra < 0 ? null : extraSwatches[extra]);
  }
}
