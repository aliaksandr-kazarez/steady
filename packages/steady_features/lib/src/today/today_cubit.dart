import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:steady_core/steady_core.dart';

import '../sources/source_catalog.dart';
import 'chart_viewport.dart';
import 'today_copy.dart';
import 'today_state.dart';

/// The Home screen: the newest reading and its trend, how fresh it is, a
/// chart that scrolls back through every stored reading, and the metrics,
/// score and moments of the day in view.
///
/// It follows the settings (unit, range, active source), the active
/// source's status, the stored readings and the log. A timer moves "now"
/// forward every [tick], so staleness, the window and the day roll over
/// without new data; tests pass a null [tick] and call [refresh].
final class TodayCubit extends Cubit<TodayState> {
  TodayCubit({
    required this.readings,
    required this.logs,
    required this.settings,
    required this.catalog,
    required this.clock,
    this.activity,
    this.tick = const Duration(minutes: 1),
    this.staleAfter = const Duration(minutes: 15),
    TodayWindow window = TodayWindow.h12,
  }) : _window = window,
       _viewport = ChartViewport(span: window.duration),
       super(TodayState.loading(clock(), window)) {
    _subs.add(settings.watch().listen(_onSettings));
    _subs.add(readings.changes.listen((_) => refresh()));
    final activity = this.activity;
    if (activity != null) {
      _subs.add(activity.changes.listen((_) => refresh()));
    }
    final every = tick;
    if (every != null) {
      _timer = Timer.periodic(every, (_) => refresh());
    }
  }

  final GlucoseRepository readings;
  final LogRepository logs;
  final SettingsStore settings;
  final SourceCatalog catalog;
  final Clock clock;

  /// Where imported sleep and steps are kept; null leaves them off the
  /// screen.
  final ActivityRepository? activity;
  final Duration? tick;
  final Duration staleAfter;

  /// How far before a span readings are loaded, so the line runs to the
  /// left edge and a rise that starts before midnight is seen whole.
  static const _margin = Duration(minutes: 30);

  /// How far back the chart's scale looks, and how often that is redone.
  static const _peakSpan = Duration(days: 14);
  static const _peakEvery = Duration(minutes: 15);

  final _subs = <StreamSubscription<Object?>>[];
  double? _recentPeak;
  DateTime? _recentPeakAt;
  StreamSubscription<SourceStatus>? _statusSub;
  StreamSubscription<List<LogEntry>>? _logSub;
  (DateTime, DateTime)? _logSpan;
  Timer? _timer;

  AppSettings? _settings;
  SourceId? _statusFor;
  SourceStatus? _status;

  /// Today and the last 24 hours: the reading, the sentence, today's day.
  GlucoseSeries _series = GlucoseSeries.empty;

  /// The stretch around the chart window once it has been moved outside
  /// [_series]; null while [_series] covers it.
  GlucoseSeries? _view;
  TimeRange? _viewSpan;
  DateTime? _earliest;
  List<LogEntry> _entries = const [];
  List<ActivitySample> _sleep = const [];
  List<ActivitySample> _steps = const [];
  TodayWindow _window;
  ChartViewport _viewport;
  TodayCache _cache = TodayCache();
  double _chartWidth = 358;
  bool _loaded = false;
  Future<void>? _loading;
  bool _again = false;

  void _onSettings(AppSettings s) {
    _settings = s;
    _cache = TodayCache();
    if (s.activeSource != _statusFor) {
      _statusFor = s.activeSource;
      _status = null;
      unawaited(_statusSub?.cancel());
      final option = catalog.byId(s.activeSource);
      _statusSub = option?.source.status.listen((st) {
        _status = st;
        _emit();
      });
    }
    refresh();
  }

  /// Loads readings and log entries again for the current time and emits.
  /// Overlapping calls are merged into one follow-up load.
  Future<void> refresh() {
    if (_loading != null) {
      _again = true;
      return _loading!;
    }
    final done = _load().whenComplete(() => _loading = null);
    _loading = done;
    return done;
  }

  Future<void> _load() async {
    do {
      _again = false;
      if (_settings == null) return;
      final now = clock();
      final until = now.add(const Duration(minutes: 1));
      final (from, to) = _span(now);
      final series = await readings.range(from, until);
      final earliest = await readings.earliestTime();
      final peakAt = _recentPeakAt;
      if (peakAt == null || now.difference(peakAt) > _peakEvery) {
        final recent = await readings.range(now.subtract(_peakSpan), until);
        _recentPeak = _peakOf(recent);
        _recentPeakAt = now;
      }

      // The chart window, when it reaches outside today's span.
      final need = _needed(now);
      GlucoseSeries? view;
      TimeRange? viewSpan;
      if (need.start.isBefore(from)) {
        final pad = _viewport.span * 2;
        final end = need.end.add(pad);
        viewSpan = TimeRange(
          need.start.subtract(pad),
          end.isAfter(until) ? until : end,
        );
        view = await readings.range(viewSpan.start, viewSpan.end);
      }
      final logFrom = viewSpan != null && viewSpan.start.isBefore(from)
          ? viewSpan.start
          : from;
      _watchLogs(logFrom, to);
      final entries = await logs.range(logFrom, to);
      // A night that ends in the span began the evening before.
      final sleep =
          await activity?.range(
            logFrom.subtract(const Duration(hours: 18)),
            to,
            kind: ActivitySampleKind.sleep,
          ) ??
          const <ActivitySample>[];
      final steps =
          await activity?.range(logFrom, to, kind: ActivitySampleKind.steps) ??
          const <ActivitySample>[];

      _series = series;
      _earliest = earliest;
      _view = view;
      _viewSpan = viewSpan;
      _entries = entries;
      _sleep = sleep;
      _steps = steps;
      _cache = TodayCache();
      _loaded = true;
      _emit();
    } while (_again && !isClosed);
  }

  /// From the earlier of local midnight and the start of a 24-hour window,
  /// to the end of today.
  (DateTime, DateTime) _span(DateTime now) {
    final day = localDay(now);
    final back = now.subtract(TodayWindow.h24.duration);
    final start = day.start.isBefore(back) ? day.start : back;
    return (start.subtract(_margin), day.end);
  }

  /// What the chart and the day in view need loaded: every local day the
  /// window touches, whole, so a day's numbers do not depend on the zoom.
  TimeRange _needed(DateTime now) {
    final window = _viewport.window(now);
    final first = localDay(window.start);
    final focus = localDay(_viewport.focus(now));
    final start = first.start.isBefore(focus.start) ? first.start : focus.start;
    final end = window.end.isAfter(focus.end) ? window.end : focus.end;
    return TimeRange(start.subtract(_margin), end);
  }

  /// Loads again when the chart has been moved near the edge of what is
  /// in memory, a little before the gap would show.
  void _ensureView() {
    final now = clock();
    final (from, _) = _span(now);
    final need = _needed(now);
    final loadedFrom = _viewSpan?.start ?? from;
    final loadedTo = _viewSpan?.end ?? now.add(const Duration(minutes: 1));
    final earliest = _earliest;
    var wantFrom = need.start.subtract(_viewport.span * 0.5);
    if (earliest != null && wantFrom.isBefore(earliest)) wantFrom = earliest;
    final wantTo = need.end.isAfter(now) ? now : need.end;
    final outside = wantFrom.isBefore(loadedFrom) || wantTo.isAfter(loadedTo);
    // Back inside today's span: drop the extra stretch.
    final surplus = _viewSpan != null && !need.start.isBefore(from);
    if (outside || surplus) unawaited(refresh());
  }

  void _watchLogs(DateTime from, DateTime to) {
    // Re-subscribe only when the span moves, not on every tick.
    if (_logSpan == (from, to)) return;
    _logSpan = (from, to);
    unawaited(_logSub?.cancel());
    _logSub = logs.watch(from, to).listen((e) {
      _entries = e;
      _emit();
    });
  }

  /// Picks the chart's zoom. A chart that was moved keeps its middle.
  void selectWindow(TodayWindow window) {
    if (window == _window) return;
    _window = window;
    _viewport = _viewport.withSpan(
      window.duration,
      now: clock(),
      earliest: _earliest,
    );
    _emit();
    _ensureView();
  }

  /// Moves the chart by [delta]; positive goes back in time. Stops at the
  /// oldest reading and at now.
  void panBy(Duration delta) {
    if (_pan(delta)) _hintSeen();
  }

  bool _pan(Duration delta) {
    final next = _viewport.pannedBy(delta, now: clock(), earliest: _earliest);
    if (next == _viewport) return false;
    _viewport = next;
    _emit();
    _ensureView();
    return true;
  }

  /// The chart has been dragged or read: the line that says how goes.
  void _hintSeen() {
    final s = _settings;
    if (s == null || s.chartHintSeen) return;
    _settings = s.copyWith(chartHintSeen: true);
    unawaited(settings.write(_settings!));
  }

  /// Steps to the day before (negative) or after the day in view and shows
  /// it whole, midnight to midnight, so what is listed under the chart is
  /// on it. At 7D the step is a week instead.
  void stepDays(int days) {
    if (_window == TodayWindow.d7) {
      _pan(Duration(days: -7 * days));
      return;
    }
    final now = clock();
    final day = localDay(_viewport.focus(now));
    // From noon, so a 23 or 25 hour day cannot skip or repeat one.
    final target = localDay(day.start.add(Duration(hours: 12 + 24 * days)));
    final next = _viewport.showingDay(target, now: now, earliest: _earliest);
    if (next == _viewport) return;
    _viewport = next;
    if (next.span == TodayWindow.h24.duration) _window = TodayWindow.h24;
    _emit();
    _ensureView();
  }

  /// Back to now.
  void goLive() {
    if (_viewport.isLive) return;
    _viewport = _viewport.toLive();
    _emit();
    _ensureView();
  }

  /// Width of the chart's plot area in logical pixels, so the line keeps
  /// one or two readings per pixel column.
  void setChartWidth(double width) {
    if (!(width > 0) || (width - _chartWidth).abs() < 1) return;
    _chartWidth = width;
    _emit();
  }

  /// The reading under the finger while scrubbing, or null when it lifts.
  void scrub(DateTime? time) {
    if (isClosed) return;
    if (time == null) {
      if (state.scrub != null) emit(state.withScrub(null));
      return;
    }
    // A reading is at most a few pixels from the finger at any zoom.
    final reach = _viewport.span * (1 / 40);
    final r = (_view ?? _series).nearest(
      time,
      tolerance: reach > const Duration(minutes: 20)
          ? reach
          : const Duration(minutes: 20),
    );
    if (r == null) {
      if (state.scrub != null) emit(state.withScrub(null));
      return;
    }
    _hintSeen();
    final band = state.range.classify(r.mgdl);
    final day = TodayCopy.dayLabel(
      startOfDay(r.time.toLocal()),
      startOfDay(clock().toLocal()),
    );
    final next = TodayScrub(
      readout: TodayReadout(
        value: state.unit.format(r.mgdl),
        unitLabel: state.unit.label,
        trend: null,
        trendLabel: TodayCopy.scrubTime(r.time),
        band: band,
      ),
      day: day,
      line: TodayCopy.scrubLine(band, day),
    );
    if (next != state.scrub) emit(state.withScrub(next));
  }

  void _emit() {
    if (isClosed) return;
    final s = _settings;
    if (s == null) return;
    if (!_loaded && s.activeSource != null) return;
    final option = catalog.byId(s.activeSource);
    // A reload while a finger rests on the chart keeps its reading up.
    final scrub = state.scrub;
    emit(
      buildTodayState(
        TodayInputs(
          now: clock(),
          window: _window,
          settings: s,
          series: _series,
          entries: _entries,
          sourceName: option?.name,
          sourceStatus: _status,
          chartWidth: _chartWidth,
          staleAfter: staleAfter,
          viewport: _viewport,
          viewSeries: _view,
          earliest: _earliest,
          cache: _cache,
          recentPeakMgdl: _recentPeak,
          sleep: _sleep,
          steps: _steps,
        ),
      ).withScrub(scrub),
    );
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    await _statusSub?.cancel();
    await _logSub?.cancel();
    return super.close();
  }
}

double? _peakOf(GlucoseSeries s) {
  double? top;
  for (final r in s.readings) {
    if (top == null || r.mgdl > top) top = r.mgdl;
  }
  return top;
}
