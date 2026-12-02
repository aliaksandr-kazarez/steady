import 'package:cupertino_ui/cupertino_ui.dart';

import 'tokens/colors.dart';
import 'tokens/metrics.dart';
import 'tokens/typography.dart';

/// All tokens for one brightness.
@immutable
class SteadyThemeData {
  const SteadyThemeData({
    required this.brightness,
    required this.colors,
    this.type = SteadyType.standard,
    this.space = const SteadySpacing(),
    this.radii = const SteadyRadii(),
    this.motion = const SteadyMotion(),
  });

  factory SteadyThemeData.dark() => const SteadyThemeData(
    brightness: Brightness.dark,
    colors: SteadyColors.dark,
  );

  factory SteadyThemeData.light() => const SteadyThemeData(
    brightness: Brightness.light,
    colors: SteadyColors.light,
  );

  factory SteadyThemeData.forBrightness(Brightness b) =>
      b == Brightness.dark ? SteadyThemeData.dark() : SteadyThemeData.light();

  final Brightness brightness;
  final SteadyColors colors;
  final SteadyType type;
  final SteadySpacing space;
  final SteadyRadii radii;
  final SteadyMotion motion;

  /// A [CupertinoThemeData] matching these tokens, for `CupertinoApp.theme`.
  CupertinoThemeData get cupertino => CupertinoThemeData(
    brightness: brightness,
    primaryColor: colors.tint,
    scaffoldBackgroundColor: colors.background,
    barBackgroundColor: colors.tabBar,
    textTheme: CupertinoTextThemeData(
      primaryColor: colors.tint,
      textStyle: type.body.copyWith(color: colors.labelPrimary),
    ),
  );

  SteadyThemeData copyWith({SteadyMotion? motion}) => SteadyThemeData(
    brightness: brightness,
    colors: colors,
    type: type,
    space: space,
    radii: radii,
    motion: motion ?? this.motion,
  );

  SteadyThemeData lerp(SteadyThemeData other, double t) => SteadyThemeData(
    brightness: t < 0.5 ? brightness : other.brightness,
    colors: colors.lerp(other.colors, t),
    type: type.lerp(other.type, t),
    space: space,
    radii: radii,
    motion: t < 0.5 ? motion : other.motion,
  );
}

/// Provides [SteadyThemeData] to the subtree, plus a matching
/// [CupertinoTheme] and default text style. Wrap the app root with it.
///
/// Animations are switched off when the platform asks to reduce motion.
class SteadyTheme extends StatelessWidget {
  const SteadyTheme({super.key, required this.data, required this.child});

  final SteadyThemeData data;
  final Widget child;

  static SteadyThemeData of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_SteadyScope>();
    assert(scope != null, 'No SteadyTheme above this widget.');
    return scope!.data;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final effective = reduce
        ? data.copyWith(motion: const SteadyMotion(enabled: false))
        : data;
    return _SteadyScope(
      data: effective,
      child: CupertinoTheme(
        data: effective.cupertino,
        child: DefaultTextStyle(
          style: effective.type.body.copyWith(
            color: effective.colors.labelPrimary,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _SteadyScope extends InheritedWidget {
  const _SteadyScope({required this.data, required super.child});

  final SteadyThemeData data;

  @override
  bool updateShouldNotify(_SteadyScope old) => old.data != data;
}

extension SteadyThemeContext on BuildContext {
  /// The nearest [SteadyThemeData].
  SteadyThemeData get steady => SteadyTheme.of(this);
}
