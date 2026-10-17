// Ported from GymMane's lib/theme/app_colors.dart (GymColors), GPLv3.
// Rebuilt on DESIGN.md's color tokens. See CREDITS.md.
import 'package:flutter/material.dart';

/// Every DESIGN.md color token for one theme mode, plus [emberShadow].
///
/// One class with three instances so [lerp] keeps theme switches smooth.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.pageBg,
    required this.surfaceBase,
    required this.surfaceRaised,
    required this.surfaceRaised2,
    required this.border,
    required this.navBg,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkTertiary,
    required this.mutedFill,
    required this.ember,
    required this.onEmber,
    required this.accent,
    required this.brass,
    required this.hpHealthy,
    required this.hpLow,
    required this.hpDebt,
    required this.hpTrail,
    required this.info,
    required this.debit,
    required this.debitSoft,
    required this.credit,
    required this.creditSoft,
    required this.review,
    required this.reviewSoft,
    required this.onReview,
    required this.catFood,
    required this.catGroceries,
    required this.catTravel,
    required this.catBills,
    required this.catShopping,
    required this.catHealth,
    required this.catEntertainment,
    required this.catTransfers,
    required this.emberShadow,
  });

  /// `page-bg`.
  final Color pageBg;

  /// `surface-base`.
  final Color surfaceBase;

  /// `surface-raised`.
  final Color surfaceRaised;

  /// `surface-raised-2`.
  final Color surfaceRaised2;

  /// `border`.
  final Color border;

  /// `nav-bg`.
  final Color navBg;

  /// `ink-primary`.
  final Color inkPrimary;

  /// `ink-secondary`.
  final Color inkSecondary;

  /// `ink-tertiary`.
  final Color inkTertiary;

  /// `muted-fill`.
  final Color mutedFill;

  /// `ember`.
  final Color ember;

  /// `on-ember`.
  final Color onEmber;

  /// `accent`.
  final Color accent;

  /// `brass`.
  final Color brass;

  /// `hp-healthy`.
  final Color hpHealthy;

  /// `hp-low`.
  final Color hpLow;

  /// `hp-debt`.
  final Color hpDebt;

  /// `hp-trail`.
  final Color hpTrail;

  /// `info`.
  final Color info;

  /// `debit`.
  final Color debit;

  /// `debit-soft`.
  final Color debitSoft;

  /// `credit`.
  final Color credit;

  /// `credit-soft`.
  final Color creditSoft;

  /// `review`.
  final Color review;

  /// `review-soft`.
  final Color reviewSoft;

  /// `on-review`.
  final Color onReview;

  /// `cat-food`.
  final Color catFood;

  /// `cat-groceries`.
  final Color catGroceries;

  /// `cat-travel`.
  final Color catTravel;

  /// `cat-bills`.
  final Color catBills;

  /// `cat-shopping`.
  final Color catShopping;

  /// `cat-health`.
  final Color catHealth;

  /// `cat-entertainment`.
  final Color catEntertainment;

  /// `cat-transfers`.
  final Color catTransfers;

  /// The soft shadow under the FAB and the celebrating medal; the only shadow token.
  final Color emberShadow;

  /// Light mode (DESIGN.md base values).
  static const light = AppColors(
    pageBg: Color(0xFFFFFEFD),
    surfaceBase: Color(0xFFF7F4F0),
    surfaceRaised: Color(0xFFFFFFFF),
    surfaceRaised2: Color(0xFFECE8E3),
    border: Color(0xFFE0DBD5),
    navBg: Color(0xF2FFFEFD),
    inkPrimary: Color(0xFF1A1713),
    inkSecondary: Color(0xFF5F574F),
    inkTertiary: Color(0xFF8A8179),
    mutedFill: Color(0xFFE9E4DE),
    ember: Color(0xFF1A1713),
    onEmber: Color(0xFFFFFFFF),
    accent: Color(0xFF9E4E27),
    brass: Color(0xFF8A6B41),
    hpHealthy: Color(0xFF3D7A52),
    hpLow: Color(0xFF9A6A12),
    hpDebt: Color(0xFFC0392B),
    hpTrail: Color(0xFFE8C9A0),
    info: Color(0xFF3268A0),
    debit: Color(0xFFB5401B),
    debitSoft: Color(0xFFFBE9E0),
    credit: Color(0xFF1D5F8A),
    creditSoft: Color(0xFFDCEBF3),
    review: Color(0xFF8A5A00),
    reviewSoft: Color(0xFFF6E2B8),
    onReview: Color(0xFFFFFFFF),
    catFood: Color(0xFFE05C13),
    catGroceries: Color(0xFF57943F),
    catTravel: Color(0xFF2E8BCA),
    catBills: Color(0xFF9674C7),
    catShopping: Color(0xFFE34D88),
    catHealth: Color(0xFF2C9486),
    catEntertainment: Color(0xFFA2811C),
    catTransfers: Color(0xFF8B8471),
    emberShadow: Color(0x1F1A1713),
  );

  /// Dark mode (`-dark` values).
  static const dark = AppColors(
    pageBg: Color(0xFF0A0908),
    surfaceBase: Color(0xFF0A0A0A),
    surfaceRaised: Color(0xFF1C1C1C),
    surfaceRaised2: Color(0xFF2B2B2B),
    border: Color(0xFF3E3E3E),
    navBg: Color(0xD90A0A0A),
    inkPrimary: Color(0xFFFFFFFF),
    inkSecondary: Color(0xFF9A9A9A),
    inkTertiary: Color(0xFF666666),
    mutedFill: Color(0xFF2A2A2A),
    ember: Color(0xFFFFFFFF),
    onEmber: Color(0xFF0A0A0A),
    accent: Color(0xFFD9A184),
    brass: Color(0xFFB98F72),
    hpHealthy: Color(0xFF8FA377),
    hpLow: Color(0xFFE0B15A),
    hpDebt: Color(0xFFE5674C),
    hpTrail: Color(0xFFF5E6C8),
    info: Color(0xFF7FA8C9),
    debit: Color(0xFFF38A63),
    debitSoft: Color(0xFF3D1D12),
    credit: Color(0xFF7CC0E8),
    creditSoft: Color(0xFF14303F),
    review: Color(0xFFF0B453),
    reviewSoft: Color(0xFF3A2F1A),
    onReview: Color(0xFF1A1713),
    catFood: Color(0xFFF08A52),
    catGroceries: Color(0xFF84C06C),
    catTravel: Color(0xFF6FB1DE),
    catBills: Color(0xFFB39AD6),
    catShopping: Color(0xFFEC86AE),
    catHealth: Color(0xFF5FCFC0),
    catEntertainment: Color(0xFFE2C056),
    catTransfers: Color(0xFFA9A495),
    emberShadow: Color(0x80000000),
  );

  /// AMOLED mode: `-amoled` values where DESIGN.md has one, dark otherwise.
  static const amoled = AppColors(
    pageBg: Color(0xFF000000),
    surfaceBase: Color(0xFF000000),
    surfaceRaised: Color(0xFF111111),
    surfaceRaised2: Color(0xFF1E1E1E),
    border: Color(0xFF2E2E2E),
    navBg: Color(0xD90A0A0A),
    inkPrimary: Color(0xFFFFFFFF),
    inkSecondary: Color(0xFF9A9A9A),
    inkTertiary: Color(0xFF666666),
    mutedFill: Color(0xFF1A1A1A),
    ember: Color(0xFFFFFFFF),
    onEmber: Color(0xFF0A0A0A),
    accent: Color(0xFFD9A184),
    brass: Color(0xFFB98F72),
    hpHealthy: Color(0xFF8FA377),
    hpLow: Color(0xFFE0B15A),
    hpDebt: Color(0xFFE5674C),
    hpTrail: Color(0xFFF5E6C8),
    info: Color(0xFF7FA8C9),
    debit: Color(0xFFF38A63),
    debitSoft: Color(0xFF3D1D12),
    credit: Color(0xFF7CC0E8),
    creditSoft: Color(0xFF14303F),
    review: Color(0xFFF0B453),
    reviewSoft: Color(0xFF3A2F1A),
    onReview: Color(0xFF1A1713),
    catFood: Color(0xFFF08A52),
    catGroceries: Color(0xFF84C06C),
    catTravel: Color(0xFF6FB1DE),
    catBills: Color(0xFFB39AD6),
    catShopping: Color(0xFFEC86AE),
    catHealth: Color(0xFF5FCFC0),
    catEntertainment: Color(0xFFE2C056),
    catTransfers: Color(0xFFA9A495),
    emberShadow: Color(0x80000000),
  );

  @override
  AppColors copyWith({
    Color? pageBg,
    Color? surfaceBase,
    Color? surfaceRaised,
    Color? surfaceRaised2,
    Color? border,
    Color? navBg,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkTertiary,
    Color? mutedFill,
    Color? ember,
    Color? onEmber,
    Color? accent,
    Color? brass,
    Color? hpHealthy,
    Color? hpLow,
    Color? hpDebt,
    Color? hpTrail,
    Color? info,
    Color? debit,
    Color? debitSoft,
    Color? credit,
    Color? creditSoft,
    Color? review,
    Color? reviewSoft,
    Color? onReview,
    Color? catFood,
    Color? catGroceries,
    Color? catTravel,
    Color? catBills,
    Color? catShopping,
    Color? catHealth,
    Color? catEntertainment,
    Color? catTransfers,
    Color? emberShadow,
  }) {
    return AppColors(
      pageBg: pageBg ?? this.pageBg,
      surfaceBase: surfaceBase ?? this.surfaceBase,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      surfaceRaised2: surfaceRaised2 ?? this.surfaceRaised2,
      border: border ?? this.border,
      navBg: navBg ?? this.navBg,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkTertiary: inkTertiary ?? this.inkTertiary,
      mutedFill: mutedFill ?? this.mutedFill,
      ember: ember ?? this.ember,
      onEmber: onEmber ?? this.onEmber,
      accent: accent ?? this.accent,
      brass: brass ?? this.brass,
      hpHealthy: hpHealthy ?? this.hpHealthy,
      hpLow: hpLow ?? this.hpLow,
      hpDebt: hpDebt ?? this.hpDebt,
      hpTrail: hpTrail ?? this.hpTrail,
      info: info ?? this.info,
      debit: debit ?? this.debit,
      debitSoft: debitSoft ?? this.debitSoft,
      credit: credit ?? this.credit,
      creditSoft: creditSoft ?? this.creditSoft,
      review: review ?? this.review,
      reviewSoft: reviewSoft ?? this.reviewSoft,
      onReview: onReview ?? this.onReview,
      catFood: catFood ?? this.catFood,
      catGroceries: catGroceries ?? this.catGroceries,
      catTravel: catTravel ?? this.catTravel,
      catBills: catBills ?? this.catBills,
      catShopping: catShopping ?? this.catShopping,
      catHealth: catHealth ?? this.catHealth,
      catEntertainment: catEntertainment ?? this.catEntertainment,
      catTransfers: catTransfers ?? this.catTransfers,
      emberShadow: emberShadow ?? this.emberShadow,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      pageBg: c(pageBg, other.pageBg),
      surfaceBase: c(surfaceBase, other.surfaceBase),
      surfaceRaised: c(surfaceRaised, other.surfaceRaised),
      surfaceRaised2: c(surfaceRaised2, other.surfaceRaised2),
      border: c(border, other.border),
      navBg: c(navBg, other.navBg),
      inkPrimary: c(inkPrimary, other.inkPrimary),
      inkSecondary: c(inkSecondary, other.inkSecondary),
      inkTertiary: c(inkTertiary, other.inkTertiary),
      mutedFill: c(mutedFill, other.mutedFill),
      ember: c(ember, other.ember),
      onEmber: c(onEmber, other.onEmber),
      accent: c(accent, other.accent),
      brass: c(brass, other.brass),
      hpHealthy: c(hpHealthy, other.hpHealthy),
      hpLow: c(hpLow, other.hpLow),
      hpDebt: c(hpDebt, other.hpDebt),
      hpTrail: c(hpTrail, other.hpTrail),
      info: c(info, other.info),
      debit: c(debit, other.debit),
      debitSoft: c(debitSoft, other.debitSoft),
      credit: c(credit, other.credit),
      creditSoft: c(creditSoft, other.creditSoft),
      review: c(review, other.review),
      reviewSoft: c(reviewSoft, other.reviewSoft),
      onReview: c(onReview, other.onReview),
      catFood: c(catFood, other.catFood),
      catGroceries: c(catGroceries, other.catGroceries),
      catTravel: c(catTravel, other.catTravel),
      catBills: c(catBills, other.catBills),
      catShopping: c(catShopping, other.catShopping),
      catHealth: c(catHealth, other.catHealth),
      catEntertainment: c(catEntertainment, other.catEntertainment),
      catTransfers: c(catTransfers, other.catTransfers),
      emberShadow: c(emberShadow, other.emberShadow),
    );
  }
}

/// `context.colors` reads the active [AppColors].
extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
