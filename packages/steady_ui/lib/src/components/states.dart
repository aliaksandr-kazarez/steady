import 'package:cupertino_ui/cupertino_ui.dart';

import '../models/ui_models.dart';
import '../theme.dart';
import 'controls.dart';
import 'icons.dart';

/// Plain text empty state with an optional tint action. No illustrations.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: t.type.headline.copyWith(color: c.labelPrimary),
          ),
          SizedBox(height: t.space.s),
          Text(
            message,
            textAlign: TextAlign.center,
            style: t.type.subhead.copyWith(color: c.labelTertiary),
          ),
          if (actionLabel != null) ...[
            SizedBox(height: t.space.s),
            PlainButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

/// Spinner with an optional line of text.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.space.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CupertinoActivityIndicator(color: t.colors.labelTertiary),
          if (message != null) ...[
            SizedBox(height: t.space.m),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: t.type.footnote.copyWith(color: t.colors.labelTertiary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Inline banner for a problem, e.g. a source that stopped sending data.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.space.m),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: c.separator, width: t.radii.hairline),
            bottom: BorderSide(color: c.separator, width: t.radii.hairline),
          ),
        ),
        child: Row(
          children: [
            SteadyIcon(
              SteadyGlyph.warning,
              size: 20,
              color: c.glucoseHigh,
              strokeWidth: 1.8,
            ),
            SizedBox(width: t.space.m),
            Expanded(
              child: Text(
                message,
                style: t.type.subhead.copyWith(color: c.labelPrimary),
              ),
            ),
            if (actionLabel != null)
              PlainButton(label: actionLabel!, onPressed: onAction),
          ],
        ),
      ),
    );
  }
}

/// Five-band time-in-range bar. [semanticLabel] summarises it,
/// e.g. "74 percent in range".
class TimeInRangeBar extends StatelessWidget {
  const TimeInRangeBar({
    super.key,
    required this.breakdown,
    required this.semanticLabel,
    this.height = 8,
  });

  final TimeInRangeBreakdown breakdown;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.steady.colors;
    final parts = breakdown.parts.where((p) => p.$2 > 0).toList();
    return Semantics(
      label: semanticLabel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: height,
          child: Row(
            // Stretch, or the childless color boxes collapse to no height.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < parts.length; i++) ...[
                if (i > 0) const SizedBox(width: 2),
                Expanded(
                  flex: (parts[i].$2 * 1000).round().clamp(1, 1000),
                  child: ColoredBox(color: c.forBandAmount(parts[i].$1)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
