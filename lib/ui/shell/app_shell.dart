// Placement, back handling, overlay style and keyboard hiding follow
// GymMane's lib/app/app_shell.dart, GPLv3. See CREDITS.md.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/app_colors.dart';
import 'nav_pill.dart';
import 'shell_entries.dart';
import 'shell_insets.dart';
import 'shell_navigation.dart';

const _overlayBase = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
  systemStatusBarContrastEnforced: false,
);

final _overlayDark = _overlayBase.copyWith(
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarIconBrightness: Brightness.light,
);

final _overlayLight = _overlayBase.copyWith(
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// The app frame: one [Navigator] per registered tab, kept alive in an
/// [IndexedStack], under the floating [NavPill].
///
/// Back closes an open sheet (a root-navigator route above the shell), then
/// pops the current tab to its root, then switches to the first tab (Home),
/// then leaves the app.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.registrations});

  final AppRegistrations registrations;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late final List<TabEntry> _tabs;
  late final List<GlobalKey<NavigatorState>> _navigators;
  late final List<Stream<int>?> _badges;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _tabs = widget.registrations.tabs.entries;
    _navigators = [for (final _ in _tabs) GlobalKey<NavigatorState>()];
    _badges = [for (final tab in _tabs) tab.badgeCount?.call(ref)];
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  /// Selects the tab registered under [id]; an unknown id is ignored.
  void _selectTab(String id) {
    final index = _tabs.indexWhere((tab) => tab.id == id);
    if (index >= 0) _select(index);
  }

  Future<void> _onBack() async {
    final navigator = _navigators[_index].currentState;
    if (navigator != null && await navigator.maybePop()) return;
    if (_index != 0) {
      _select(0);
      return;
    }
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? _overlayDark : _overlayLight,
        child: Material(
          color: context.colors.pageBg,
          child: ShellNavigation(
            onSelectTab: _selectTab,
            child: Stack(
              children: [
                Positioned.fill(
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (var i = 0; i < _tabs.length; i++)
                        TickerMode(
                          enabled: i == _index,
                          child: Navigator(
                            key: _navigators[i],
                            onGenerateRoute: (settings) =>
                                MaterialPageRoute<void>(
                                  settings: settings,
                                  builder: _tabs[i].root,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: kNavPillMargin,
                  right: kNavPillMargin,
                  bottom:
                      kNavPillMargin + MediaQuery.viewPaddingOf(context).bottom,
                  // Hidden, not removed, so badge subscriptions survive the
                  // keyboard.
                  child: Visibility(
                    visible: !keyboardOpen,
                    maintainState: true,
                    child: NavPill(
                      tabs: _tabs,
                      badges: _badges,
                      selectedIndex: _index,
                      onSelect: _select,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
