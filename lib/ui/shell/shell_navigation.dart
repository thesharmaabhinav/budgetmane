import 'package:flutter/widgets.dart';

/// Lets a page inside a tab ask the shell to switch tabs, for example
/// Home's health card opening the Budgets tab.
///
/// `AppShell` provides it above every tab's navigator.
class ShellNavigation extends InheritedWidget {
  const ShellNavigation({
    super.key,
    required this.onSelectTab,
    required super.child,
  });

  /// The shell's tab switch, called by [selectTab].
  final void Function(String id) onSelectTab;

  /// Selects the tab registered under [id] (see `TabId`). An id with no
  /// registered tab is ignored.
  void selectTab(String id) => onSelectTab(id);

  /// The nearest [ShellNavigation] above [context], or null outside the
  /// shell.
  static ShellNavigation? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ShellNavigation>();

  @override
  bool updateShouldNotify(ShellNavigation oldWidget) => false;
}
