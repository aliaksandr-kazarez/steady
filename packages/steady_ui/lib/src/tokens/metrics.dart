import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// Spacing on a 4 pt grid.
@immutable
class SteadySpacing {
  const SteadySpacing();

  double get xxs => 2;
  double get xs => 4;
  double get s => 8;
  double get m => 12;
  double get l => 16;
  double get xl => 20;
  double get xxl => 24;
  double get xxxl => 32;

  /// Side padding of a screen.
  double get screen => 16;

  /// Side padding of an article.
  double get article => 20;
}

/// Corner radii and fixed sizes.
@immutable
class SteadyRadii {
  const SteadyRadii();

  double get segment => 7;
  double get segmentedTrack => 9;
  double get groupedList => 10;
  double get panel => 14;
  double get button => 12;
  double get sheet => 12;
  double get chip => 16;

  double get hairline => 0.5;
  double get minTouchTarget => 44;
  double get buttonHeight => 50;
  double get segmentedHeight => 34;
  double get rowHeight => 44;
  double get tabBarHeight => 82;
}

/// Durations and curves. When animations are disabled every duration is 0.
@immutable
class SteadyMotion {
  const SteadyMotion({this.enabled = true});

  final bool enabled;

  Duration get fast => _d(150);
  Duration get standard => _d(250);
  Duration get live => _d(600);
  Duration get sheet => _d(350);

  Curve get fastCurve => Curves.easeOut;
  Curve get standardCurve => Curves.easeInOut;
  Curve get liveCurve => Curves.easeOut;

  Duration _d(int ms) => enabled ? Duration(milliseconds: ms) : Duration.zero;
}
