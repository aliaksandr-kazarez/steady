import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_ui/steady_ui.dart';

/// The tabs with the Steady tab bar under them.
class TabShell extends StatelessWidget {
  const TabShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    // While the keyboard is up it covers the tab bar, as on iOS: the page
    // ends at the keyboard instead, so a button pinned to its bottom stays
    // in view.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: context.steady.colors.background,
      child: Column(
        children: [
          Expanded(
            child: MediaQuery.removeViewInsets(
              context: context,
              removeBottom: true,
              child: shell,
            ),
          ),
          if (keyboard > 0)
            SizedBox(key: const Key('tabs.keyboard'), height: keyboard)
          else
            SteadyTabBar(
              key: const Key('tabs'),
              items: SteadyTabItem.standard,
              index: shell.currentIndex,
              onTap: (i) =>
                  shell.goBranch(i, initialLocation: i == shell.currentIndex),
            ),
        ],
      ),
    );
  }
}
