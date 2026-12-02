# steady_ui

Steady's design system: tokens, theme, presentational components and the UI models they take. Flutter only; it never imports domain packages.

```dart
final theme = SteadyThemeData.dark();
CupertinoApp(
  theme: theme.cupertino,
  builder: (context, child) => SteadyTheme(data: theme, child: child!),
);
```

- `lib/steady_ui.dart`: tokens, `SteadyTheme`, components, UI models.
- `lib/gallery.dart`: `steadyCatalog`, every component in its main states with sample data. The gallery app in `example/` and the golden tests both render it.
- Tests: `flutter test` (widget, semantics and token contrast tests) and goldens for every catalog entry in dark, light and 1.6x text (`flutter test --update-goldens --tags golden` on Linux to regenerate).
- `GlucoseChart` (`lib/src/chart/`, spec section 8) draws a `ChartSeries` for a `TimeWindow`: monotone curve through every point, target band, amber above and red below the band, meals and activity, peak marker, now dot and a scrub readout. Logic builds the series with `buildPlotSeries` in `steady_core` and supplies every label through `GlucoseChartLabels`; the widget never formats or converts. Map each `PlotPoint` to a `ChartPoint` one to one.
