import 'package:flutter_test/flutter_test.dart';
import 'package:local_media_downloader/domain/download_state_machine.dart';
import 'package:local_media_downloader/domain/engine_contract.dart';

void main() {
  test('media model strips thumbnail credentials and signed URL parameters', () {
    final media = MediaInfo(
      title: 'Example',
      formats: const [],
      sourceHost: 'https://user:password@media.example/watch?token=secret',
      thumbnailUri: Uri.parse('https://user:password@img.example/thumb.jpg?sig=secret#part'),
    );
    expect(media.sourceHost, 'media.example');
    expect(media.thumbnailUri?.toString(), 'https://img.example/thumb.jpg');
    expect(media.thumbnailUri?.toString(), isNot(contains('secret')));
  });

  const initial = DownloadState(
    taskId: 'task-a',
    attemptId: 'attempt-1',
    engineSessionId: 'session-1',
  );

  DownloadEvent event({
    String taskId = 'task-a',
    String attemptId = 'attempt-1',
    String sessionId = 'session-1',
    int sequence = 1,
    DownloadEventKind kind = DownloadEventKind.phaseChanged,
    DownloadPhase? phase,
    DownloadProgress? progress,
    DownloadError? error,
    String? publishedLocation,
  }) => DownloadEvent(
        taskId: taskId,
        attemptId: attemptId,
        engineSessionId: sessionId,
        sequence: sequence,
        timestamp: DateTime.utc(2026),
        kind: kind,
        phase: phase,
        progress: progress,
        error: error,
        publishedLocation: publishedLocation,
      );

  test('accepts a valid extract-transfer-publish progression', () {
    var state = initial;
    for (final phase in [
      DownloadPhase.extracting,
      DownloadPhase.transferring,
      DownloadPhase.processing,
      DownloadPhase.verifying,
      DownloadPhase.publishing,
    ]) {
      final result = DownloadStateMachine.apply(
        state,
        event(sequence: state.lastSequence + 1, phase: phase),
      );
      expect(result.accepted, isTrue, reason: 'transition to $phase');
      state = result.state;
    }

    final done = DownloadStateMachine.apply(
      state,
      event(
        sequence: state.lastSequence + 1,
        kind: DownloadEventKind.completed,
        publishedLocation: '/media/final.mp4',
      ),
    );
    expect(done.accepted, isTrue);
    expect(done.state.phase, DownloadPhase.completed);
    expect(done.state.publishedLocation, '/media/final.mp4');
  });

  test('ignores events from old attempts, sessions, tasks, and sequence numbers', () {
    final staleEvents = [
      event(attemptId: 'attempt-0'),
      event(sessionId: 'session-0'),
      event(taskId: 'task-other'),
      event(sequence: 0),
    ];
    for (final stale in staleEvents) {
      final result = DownloadStateMachine.apply(initial, stale);
      expect(result.accepted, isFalse);
      expect(result.state, same(initial));
    }
  });

  test('accepts repeated phase observations while advancing event order', () {
    final extracting = DownloadStateMachine.apply(
      initial,
      event(sequence: 1, phase: DownloadPhase.extracting),
    ).state;
    final repeated = DownloadStateMachine.apply(
      extracting,
      event(sequence: 2, phase: DownloadPhase.extracting),
    );
    expect(repeated.accepted, isTrue);
    expect(repeated.state.phase, DownloadPhase.extracting);
    expect(repeated.state.lastSequence, 2);
  });

  test('a full progress fraction is not a completion event', () {
    final extracting = DownloadStateMachine.apply(
      initial,
      event(phase: DownloadPhase.extracting),
    ).state;
    final transferring = DownloadStateMachine.apply(
      extracting,
      event(sequence: 2, phase: DownloadPhase.transferring),
    ).state;
    final result = DownloadStateMachine.apply(
      transferring,
      event(
        sequence: 3,
        kind: DownloadEventKind.progress,
        progress: const DownloadProgress(fraction: 1),
      ),
    );
    expect(result.accepted, isTrue);
    expect(result.state.phase, DownloadPhase.transferring);
    expect(result.state.isTerminal, isFalse);
  });

  test('completion is rejected before publication and requires a location', () {
    final premature = DownloadStateMachine.apply(
      initial,
      event(kind: DownloadEventKind.completed, publishedLocation: '/media/file'),
    );
    expect(premature.accepted, isFalse);
    expect(premature.state, same(initial));

    var state = initial;
    var sequence = 0;
    for (final phase in [
      DownloadPhase.extracting,
      DownloadPhase.transferring,
      DownloadPhase.verifying,
      DownloadPhase.publishing,
    ]) {
      state = DownloadStateMachine.apply(
        state,
        event(sequence: ++sequence, phase: phase),
      ).state;
    }
    final missingLocation = DownloadStateMachine.apply(
      state,
      event(sequence: ++sequence, kind: DownloadEventKind.completed),
    );
    expect(missingLocation.accepted, isFalse);
    expect(missingLocation.state.phase, DownloadPhase.publishing);
  });

  test('terminal states reject later events; failures carry categories', () {
    final failed = DownloadStateMachine.apply(
      initial,
      event(
        kind: DownloadEventKind.failed,
        error: const DownloadError(
          category: DownloadErrorCategory.network,
          message: 'Network unavailable',
          retryable: true,
        ),
      ),
    );
    expect(failed.accepted, isTrue);
    expect(failed.state.error?.category, DownloadErrorCategory.network);
    final later = DownloadStateMachine.apply(
      failed.state,
      event(sequence: 2, phase: DownloadPhase.extracting),
    );
    expect(later.accepted, isFalse);
  });
}
