// The pill, its sliding selection blob and the glass come from GymMane's
// lib/app/app_shell.dart (_NavBar, _LiquidPill), GPLv3. See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import '../widgets/app_icon.dart';
import 'glass_surface.dart';
import 'shell_entries.dart';

/// Height of the nav pill. With the bottom margin it stays inside
/// `AppSpacing.navClearance`.
const double kNavPillHeight = 64;

/// Backdrop blur behind the pill, in sigma.
const double kNavPillBlur = 16;

/// The selection blob's corner radius, inset from the pill's top and bottom,
/// and widest width.
const double kNavBlobRadius = 24;
const double kNavBlobInset = 10;
const double kNavBlobMaxWidth = 72;

/// Blob opacity of `inkPrimary` in light and dark themes.
const double kNavBlobAlphaLight = 0.07;
const double kNavBlobAlphaDark = 0.10;

/// How long the blob takes to slide to a newly selected tab.
const Duration kNavBlobSlide = Duration(milliseconds: 300);
const Curve kNavBlobCurve = Curves.easeOutCubic;

/// Counts above this show `appNavBadgeOverflow`.
const int kNavBadgeMax = 99;

/// Badge geometry: smallest size, side padding, and offset from the icon's
/// top-right corner.
const double kNavBadgeMinSize = 16;
const double kNavBadgePadding = 4;
const double kNavBadgeOffset = 8;

/// The floating glass nav pill: one equal-width item per tab, a blob behind
/// the active one, and an optional review badge per tab.
class NavPill extends StatelessWidget {
  const NavPill({
    super.key,
    required this.tabs,
    required this.badges,
    required this.selectedIndex,
    required this.onSelect,
  });

  /// Identifies the selection blob's [AnimatedPositioned].
  static const Key blobKey = ValueKey(#navBlob);

  final List<TabEntry> tabs;

  /// One stream (or null) per tab, in [tabs] order.
  final List<Stream<int>?> badges;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blobColor = colors.inkPrimary.withValues(
      alpha: dark ? kNavBlobAlphaDark : kNavBlobAlphaLight,
    );
    final slide = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : kNavBlobSlide;

    return SizedBox(
      height: kNavPillHeight,
      child: GlassSurface(
        radius: AppRadius.full,
        blur: kNavPillBlur,
        tint: colors.navBg,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final slot = constraints.maxWidth / tabs.length;
            final blobWidth = slot < kNavBlobMaxWidth ? slot : kNavBlobMaxWidth;
            return Stack(
              children: [
                AnimatedPositioned(
                  key: blobKey,
                  duration: slide,
                  curve: kNavBlobCurve,
                  left: slot * selectedIndex + (slot - blobWidth) / 2,
                  width: blobWidth,
                  top: kNavBlobInset,
                  bottom: kNavBlobInset,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: blobColor,
                      borderRadius: BorderRadius.circular(kNavBlobRadius),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      Expanded(
                        child: _NavItem(
                          tab: tabs[i],
                          badge: badges[i],
                          selected: i == selectedIndex,
                          onTap: () => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.badge,
    required this.selected,
    required this.onTap,
  });

  final TabEntry tab;
  final Stream<int>? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final label = tab.label(l10n);
    final color = selected ? colors.ember : colors.inkSecondary;

    return StreamBuilder<int>(
      stream: badge,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        return Semantics(
          button: true,
          selected: selected,
          label: count > 0 ? l10n.appNavBadgeSemantics(label, count) : label,
          onTap: onTap,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: AppSpacing.touchMin,
                minHeight: AppSpacing.touchMin,
              ),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AppIcon(
                            tab.regular,
                            tab.fill,
                            active: selected,
                            color: color,
                          ),
                          if (count > 0)
                            Positioned(
                              top: -kNavBadgeOffset,
                              left: AppIconSize.medium.value - kNavBadgeOffset,
                              child: _Badge(count: count),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s1),
                      Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: AppTypography.navLabel.copyWith(color: color),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// `nav-badge`: `on-review` text on `review`.
class _Badge extends StatelessWidget {
  const _Badge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = count > kNavBadgeMax
        ? AppLocalizations.of(context).appNavBadgeOverflow
        : NumberFormat.decimalPattern(
            Localizations.localeOf(context).toLanguageTag(),
          ).format(count);
    return Container(
      constraints: const BoxConstraints(
        minWidth: kNavBadgeMinSize,
        minHeight: kNavBadgeMinSize,
      ),
      padding: const EdgeInsets.symmetric(horizontal: kNavBadgePadding),
      decoration: BoxDecoration(
        color: colors.review,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: AppTypography.navLabel.copyWith(
          color: colors.onReview,
          height: 1,
        ),
      ),
    );
  }
}
