import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart';

/// Opens the "What is this?" sheet for one number on the Insights screen.
Future<void> showMetricInfo(BuildContext context, InsightText info) =>
    showCupertinoModalPopup<void>(
      context: context,
      builder: (_) => MetricInfoSheet(info: info),
    );

/// A short sheet that explains one metric: title, body and Done.
class MetricInfoSheet extends StatelessWidget {
  const MetricInfoSheet({super.key, required this.info});

  final InsightText info;

  @override
  Widget build(BuildContext context) {
    final t = context.steady;
    final c = t.colors;
    return Container(
      key: const Key('insights.info'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(t.radii.sheet),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        t.space.screen,
        t.space.s,
        t.space.screen,
        0,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: c.labelQuaternary,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        info.title,
                        style: t.type.headline.copyWith(color: c.labelPrimary),
                      ),
                    ),
                  ),
                  PlainButton(
                    key: const Key('insights.info.done'),
                    label: Templates.infoDone,
                    emphasized: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            SizedBox(height: t.space.xs),
            Text(
              info.body,
              style: t.type.body.copyWith(
                color: c.labelSecondary,
                height: 1.45,
              ),
            ),
            SizedBox(height: t.space.xxl),
          ],
        ),
      ),
    );
  }
}
