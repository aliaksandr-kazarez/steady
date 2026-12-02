import 'package:cupertino_ui/cupertino_ui.dart';

/// A go_router page that presents its content as an iOS-style sheet over
/// the current screen. [builder] gets the sheet's scroll controller, so a
/// drag down on scrolled-to-top content dismisses it.
class SheetPage<T> extends Page<T> {
  const SheetPage({super.key, required this.builder});

  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  @override
  Route<T> createRoute(BuildContext context) =>
      CupertinoSheetRoute<T>(settings: this, scrollableBuilder: builder);
}
