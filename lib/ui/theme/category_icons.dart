import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// A category glyph in both Phosphor forms: Regular normally, Fill when
/// selected.
@immutable
class CategoryIconPair {
  const CategoryIconPair(this.regular, this.fill);

  final IconData regular;
  final IconData fill;
}

/// The fixed icon set a category's `iconKey` points into.
abstract final class CategoryIcons {
  /// The `transfers` glyph, used for an unknown key.
  static const String fallbackKey = 'arrowsLeftRight';

  /// Every icon in picker order: the eight seed glyphs, then the extras.
  static const Map<String, CategoryIconPair> all = {
    'forkKnife': CategoryIconPair(
      PhosphorIconsRegular.forkKnife,
      PhosphorIconsFill.forkKnife,
    ),
    'shoppingCart': CategoryIconPair(
      PhosphorIconsRegular.shoppingCart,
      PhosphorIconsFill.shoppingCart,
    ),
    'airplaneTilt': CategoryIconPair(
      PhosphorIconsRegular.airplaneTilt,
      PhosphorIconsFill.airplaneTilt,
    ),
    'receipt': CategoryIconPair(
      PhosphorIconsRegular.receipt,
      PhosphorIconsFill.receipt,
    ),
    'shoppingBag': CategoryIconPair(
      PhosphorIconsRegular.shoppingBag,
      PhosphorIconsFill.shoppingBag,
    ),
    'heartbeat': CategoryIconPair(
      PhosphorIconsRegular.heartbeat,
      PhosphorIconsFill.heartbeat,
    ),
    'filmSlate': CategoryIconPair(
      PhosphorIconsRegular.filmSlate,
      PhosphorIconsFill.filmSlate,
    ),
    'arrowsLeftRight': CategoryIconPair(
      PhosphorIconsRegular.arrowsLeftRight,
      PhosphorIconsFill.arrowsLeftRight,
    ),
    'house': CategoryIconPair(
      PhosphorIconsRegular.house,
      PhosphorIconsFill.house,
    ),
    'car': CategoryIconPair(PhosphorIconsRegular.car, PhosphorIconsFill.car),
    'gasPump': CategoryIconPair(
      PhosphorIconsRegular.gasPump,
      PhosphorIconsFill.gasPump,
    ),
    'coffee': CategoryIconPair(
      PhosphorIconsRegular.coffee,
      PhosphorIconsFill.coffee,
    ),
    'gift': CategoryIconPair(PhosphorIconsRegular.gift, PhosphorIconsFill.gift),
    'graduationCap': CategoryIconPair(
      PhosphorIconsRegular.graduationCap,
      PhosphorIconsFill.graduationCap,
    ),
    'pawPrint': CategoryIconPair(
      PhosphorIconsRegular.pawPrint,
      PhosphorIconsFill.pawPrint,
    ),
    'barbell': CategoryIconPair(
      PhosphorIconsRegular.barbell,
      PhosphorIconsFill.barbell,
    ),
    'wrench': CategoryIconPair(
      PhosphorIconsRegular.wrench,
      PhosphorIconsFill.wrench,
    ),
    'lightning': CategoryIconPair(
      PhosphorIconsRegular.lightning,
      PhosphorIconsFill.lightning,
    ),
    'phone': CategoryIconPair(
      PhosphorIconsRegular.phone,
      PhosphorIconsFill.phone,
    ),
    'tShirt': CategoryIconPair(
      PhosphorIconsRegular.tShirt,
      PhosphorIconsFill.tShirt,
    ),
    'bus': CategoryIconPair(PhosphorIconsRegular.bus, PhosphorIconsFill.bus),
    'book': CategoryIconPair(PhosphorIconsRegular.book, PhosphorIconsFill.book),
    'gameController': CategoryIconPair(
      PhosphorIconsRegular.gameController,
      PhosphorIconsFill.gameController,
    ),
    'piggyBank': CategoryIconPair(
      PhosphorIconsRegular.piggyBank,
      PhosphorIconsFill.piggyBank,
    ),
  };

  /// The key [resolve] actually renders for [key].
  static String effectiveKey(String key) =>
      all.containsKey(key) ? key : fallbackKey;

  /// The glyphs for [key], or the `transfers` glyphs when it is unknown.
  static CategoryIconPair resolve(String key) => all[effectiveKey(key)]!;
}
