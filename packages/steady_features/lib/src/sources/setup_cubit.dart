import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'sources_cubit.dart';

@immutable
final class SetupState {
  const SetupState({
    required this.sourceName,
    required this.step,
    this.busy = false,
  });

  final String sourceName;
  final SetupStep step;

  /// True while an answer is being processed.
  final bool busy;

  bool get done => step is SetupDone;

  SetupState copyWith({SetupStep? step, bool? busy}) => SetupState(
    sourceName: sourceName,
    step: step ?? this.step,
    busy: busy ?? this.busy,
  );

  @override
  bool operator ==(Object other) =>
      other is SetupState &&
      other.sourceName == sourceName &&
      identical(other.step, step) &&
      other.busy == busy;

  @override
  int get hashCode => Object.hash(sourceName, step, busy);
}

/// Drives one [SourceSetupFlow] for the generic setup screen.
final class SetupCubit extends Cubit<SetupState> {
  SetupCubit({
    required this.flow,
    required String sourceName,
    this.onDone,
    this.log,
  }) : super(SetupState(sourceName: sourceName, step: flow.current)) {
    _sub = flow.steps.listen(_onStep);
  }

  final SourceSetupFlow flow;
  final FutureOr<void> Function()? onDone;
  final DiagnosticsSink? log;
  late final StreamSubscription<SetupStep> _sub;
  bool _finished = false;

  void _onStep(SetupStep step) {
    if (isClosed) return;
    emit(state.copyWith(step: step));
    if (step is SetupFailed) {
      log?.add(
        'setup',
        '${state.sourceName}: failed ${step.kind.name}'
            '${step.body == null ? '' : ' ${step.body}'}',
      );
    }
  }

  /// Answers the current step: [SetupRetry] on a failure, field values on a
  /// credentials step, otherwise continue.
  Future<void> submit([Map<String, String> fields = const {}]) async {
    if (state.busy || state.done || isClosed) return;
    final step = state.step;
    final SetupInput input = switch (step) {
      SetupFailed() => const SetupRetry(),
      SetupCredentials() => SetupFieldsInput(fields),
      _ => const SetupContinue(),
    };
    if (step is SetupFailed && !step.canRetry) return;
    if (step is SetupSearching) return;
    emit(state.copyWith(busy: true));
    await flow.submit(input);
    if (isClosed) return;
    emit(state.copyWith(step: flow.current, busy: false));
    if (flow.current is SetupDone && !_finished) {
      _finished = true;
      log?.add('setup', '${state.sourceName}: done');
      await onDone?.call();
    }
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    if (!_finished) await flow.cancel();
    return super.close();
  }
}
