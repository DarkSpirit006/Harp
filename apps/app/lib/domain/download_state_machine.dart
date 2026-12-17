import 'engine_contract.dart';

class DownloadState {
  const DownloadState({
    required this.taskId,
    required this.attemptId,
    required this.engineSessionId,
    this.phase = DownloadPhase.queued,
    this.lastSequence = 0,
    this.progress,
    this.error,
    this.publishedLocation,
  });

  final String taskId;
  final String attemptId;
  final String engineSessionId;
  final DownloadPhase phase;
  final int lastSequence;
  final DownloadProgress? progress;
  final DownloadError? error;
  final String? publishedLocation;

  bool get isTerminal => const {
        DownloadPhase.completed,
        DownloadPhase.failed,
        DownloadPhase.canceled,
      }.contains(phase);
}

class EventApplyResult {
  const EventApplyResult._(this.state, this.accepted, this.reason);

  factory EventApplyResult.accepted(DownloadState state) =>
      EventApplyResult._(state, true, null);
  factory EventApplyResult.ignored(DownloadState state, String reason) =>
      EventApplyResult._(state, false, reason);

  final DownloadState state;
  final bool accepted;
  final String? reason;
}

/// Validates engine event identity, ordering, and legal task transitions.
/// A caller may persist state only when [EventApplyResult.accepted] is true.
class DownloadStateMachine {
  static EventApplyResult apply(DownloadState current, DownloadEvent event) {
    if (event.taskId != current.taskId) {
      return EventApplyResult.ignored(current, 'task mismatch');
    }
    if (event.attemptId != current.attemptId) {
      return EventApplyResult.ignored(current, 'stale attempt');
    }
    if (event.engineSessionId != current.engineSessionId) {
      return EventApplyResult.ignored(current, 'stale engine session');
    }
    if (event.sequence <= current.lastSequence) {
      return EventApplyResult.ignored(current, 'out-of-order event');
    }
    if (current.isTerminal) {
      return EventApplyResult.ignored(current, 'task is terminal');
    }

    var nextPhase = current.phase;
    var nextProgress = current.progress;
    var nextError = current.error;
    var nextLocation = current.publishedLocation;

    switch (event.kind) {
      case DownloadEventKind.phaseChanged:
        final requested = event.phase;
        if (requested == null ||
            (requested != current.phase && !_canTransition(current.phase, requested))) {
          return EventApplyResult.ignored(current, 'invalid phase transition');
        }
        nextPhase = requested;
        break;
      case DownloadEventKind.metadata:
        if (current.phase != DownloadPhase.extracting || event.mediaInfo == null) {
          return EventApplyResult.ignored(current, 'metadata outside extraction');
        }
        nextPhase = DownloadPhase.reviewing;
        break;
      case DownloadEventKind.progress:
        if (current.phase != DownloadPhase.transferring || event.progress == null) {
          return EventApplyResult.ignored(current, 'progress outside transfer');
        }
        nextProgress = event.progress;
        break;
      case DownloadEventKind.completed:
        if (current.phase != DownloadPhase.publishing ||
            event.publishedLocation == null || event.publishedLocation!.isEmpty) {
          return EventApplyResult.ignored(current, 'completion requires publication');
        }
        nextPhase = DownloadPhase.completed;
        nextLocation = event.publishedLocation;
        break;
      case DownloadEventKind.failed:
        if (event.error == null) {
          return EventApplyResult.ignored(current, 'failure requires an error category');
        }
        nextPhase = DownloadPhase.failed;
        nextError = event.error;
        break;
      case DownloadEventKind.canceled:
        nextPhase = DownloadPhase.canceled;
        nextError = event.error;
        break;
    }

    return EventApplyResult.accepted(DownloadState(
      taskId: current.taskId,
      attemptId: current.attemptId,
      engineSessionId: current.engineSessionId,
      phase: nextPhase,
      lastSequence: event.sequence,
      progress: nextProgress,
      error: nextError,
      publishedLocation: nextLocation,
    ));
  }

  static bool _canTransition(DownloadPhase from, DownloadPhase to) {
    const transitions = <DownloadPhase, Set<DownloadPhase>>{
      DownloadPhase.queued: {DownloadPhase.extracting},
      DownloadPhase.extracting: {
        DownloadPhase.reviewing,
        DownloadPhase.transferring,
      },
      DownloadPhase.reviewing: {
        DownloadPhase.queued,
        DownloadPhase.transferring,
      },
      DownloadPhase.transferring: {
        DownloadPhase.processing,
        DownloadPhase.verifying,
      },
      DownloadPhase.processing: {DownloadPhase.verifying},
      DownloadPhase.verifying: {DownloadPhase.publishing},
      DownloadPhase.publishing: {},
      DownloadPhase.completed: {},
      DownloadPhase.failed: {},
      DownloadPhase.canceled: {},
    };
    return transitions[from]?.contains(to) ?? false;
  }
}
