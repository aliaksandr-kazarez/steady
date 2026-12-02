import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:steady_ui/steady_ui.dart';

/// The tabs with the Steady tab bar under them.
class TabShell extends StatelessWidget {
  const TabShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.steady.colors.background,
      child: Column(
        children: [
          Expanded(child: shell),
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
