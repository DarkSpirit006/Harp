import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_media_downloader/domain/engine_contract.dart';
import 'package:local_media_downloader/download_controller.dart';
import 'package:local_media_downloader/worker_client.dart';

void main() {
  test('URL validation rejects local/private targets without contacting a worker', () {
    final controller = DownloadController();
    addTearDown(controller.dispose);
    for (final url in [
      'http://localhost/item',
      'http://127.0.0.1/item',
      'http://192.168.1.5/item',
      'http://[fd00::1]/item',
    ]) {
      expect(controller.validateUrl(url), contains('Local and private'));
    }
  });

  test('analyzes, reviews, downloads, verifies, and publishes a selected format', () async {
    final destination = await Directory.systemTemp.createTemp('harp-controller-');
    final transport = FakeWorkerTransport(destination.path);
    final controller = DownloadController(workerStarter: () async => transport);
    addTearDown(() async {
      controller.dispose();
      await transport.close();
      await destination.delete(recursive: true);
    });

    await controller.connect();
    final media = await controller.analyze(
      url: 'https://media.example/watch?token=secret',
      outputDirectory: destination.path,
    );

    expect(media, isNotNull);
    expect(media!.title, 'Authorized fixture');
    expect(media.formats.map((format) => format.id), ['muxed-720']);
    expect(controller.analyzedUrl, 'https://media.example/watch?token=secret');

    final error = await controller.enqueue(
      url: 'https://media.example/watch?token=secret',
      outputDirectory: destination.path,
      mode: 'video',
      formatId: 'muxed-720',
    );

    expect(error, isNull);
    expect(controller.tasks.single.status, DownloadStatus.completed);
    expect(controller.tasks.single.domainState.phase, DownloadPhase.completed);
    expect(controller.tasks.single.domainState.publishedLocation,
        '${destination.path}${Platform.pathSeparator}fixture.mp4');
    expect(File('${destination.path}/fixture.mp4').readAsBytesSync(), [1, 2, 3, 4]);
    expect(transport.requests.where((request) => request['command'] == 'enqueue').single['formatId'],
        'muxed-720');
  });

  test('analysis rejects playlists with an explicit explanation', () async {
    final destination = await Directory.systemTemp.createTemp('harp-playlist-');
    final transport = FakeWorkerTransport(destination.path, playlist: true);
    final controller = DownloadController(workerStarter: () async => transport);
    addTearDown(() async {
      controller.dispose();
      await transport.close();
      await destination.delete(recursive: true);
    });

    await controller.connect();
    final result = await controller.analyze(
      url: 'https://media.example/playlist',
      outputDirectory: destination.path,
    );

    expect(result, isNull);
    expect(controller.analysisMessage, contains('Playlist links are not supported'));
    expect(controller.analyzedMedia, isNull);
  });

  test('events from the wrong session and stale sequence cannot change task state', () async {
    final destination = await Directory.systemTemp.createTemp('harp-stale-');
    final transport = FakeWorkerTransport(destination.path, injectStaleEvents: true);
    final controller = DownloadController(workerStarter: () async => transport);
    addTearDown(() async {
      controller.dispose();
      await transport.close();
      await destination.delete(recursive: true);
    });

    await controller.connect();
    await controller.analyze(
      url: 'https://media.example/watch',
      outputDirectory: destination.path,
    );
    await controller.enqueue(
      url: 'https://media.example/watch',
      outputDirectory: destination.path,
      mode: 'video',
      formatId: 'muxed-720',
    );
    final task = controller.tasks.single;
    expect(task.status, DownloadStatus.completed);
    expect(task.domainState.phase, DownloadPhase.completed);
    transport.emit(<String, dynamic>{
      'type': 'stage',
      'taskId': task.id,
      'attemptId': task.attemptId,
      'engineSessionId': transport.sessionId,
      'sequence': 7,
      'stage': 'extracting',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
    });
    await Future<void>.delayed(Duration.zero);
    expect(task.status, DownloadStatus.completed);
    expect(task.domainState.phase, DownloadPhase.completed);
  });

  test('controller rejects enqueue until analysis and a supported format exist', () async {
    final destination = await Directory.systemTemp.createTemp('harp-capability-');
    final transport = FakeWorkerTransport(destination.path, downloadCapability: false);
    final controller = DownloadController(workerStarter: () async => transport);
    addTearDown(() async {
      controller.dispose();
      await transport.close();
      await destination.delete(recursive: true);
    });

    await controller.connect();
    await controller.analyze(
      url: 'https://media.example/watch',
      outputDirectory: destination.path,
    );
    final error = await controller.enqueue(
      url: 'https://media.example/watch',
      outputDirectory: destination.path,
      mode: 'video',
      formatId: 'muxed-720',
    );
    expect(error, contains('not ready'));
    expect(transport.requests.where((request) => request['command'] == 'enqueue'), isEmpty);
  });
}

class FakeWorkerTransport implements DesktopWorkerTransport {
  FakeWorkerTransport(
    this.destination, {
    this.playlist = false,
    this.injectStaleEvents = false,
    this.downloadCapability = true,
  });

  final String destination;
  final bool playlist;
  final bool injectStaleEvents;
  final bool downloadCapability;
  final String sessionId = 'fake-session';
  final StreamController<Map<String, dynamic>> _events =
      StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final List<Map<String, dynamic>> requests = [];
  int _downloadSequence = 0;
  bool _closed = false;

  @override
  Stream<Map<String, dynamic>> get events => _events.stream;

  @override
  String? get engineSessionId => sessionId;

  @override
  Future<int> get exitCode async => 0;

  @override
  Future<Map<String, dynamic>> waitForHandshake({Duration timeout = const Duration(seconds: 5)}) async {
    emit(<String, dynamic>{
      'type': 'accepted',
      'protocolVersion': workerProtocolVersion,
      'requestId': 'hello',
      'engineSessionId': sessionId,
      'capabilities': <String, dynamic>{
        'extractInfo': true,
        'download': downloadCapability,
        'ytDlpInstalled': true,
        'audioExtraction': false,
        'ffmpegConfigured': false,
        'mediaVerification': true,
      },
    });
    return <String, dynamic>{
      'extractInfo': true,
      'download': downloadCapability,
      'ytDlpInstalled': true,
      'audioExtraction': false,
      'ffmpegConfigured': false,
      'mediaVerification': true,
    };
  }

  @override
  void send(Map<String, dynamic> request) {
    requests.add(Map<String, dynamic>.from(request));
    switch (request['command']) {
      case 'extract':
        _emitTask(request, <String, dynamic>{'type': 'accepted', 'sequence': 1});
        _emitTask(request, <String, dynamic>{
          'type': 'metadata',
          'sequence': 2,
          'media': <String, dynamic>{
            'title': 'Authorized fixture',
            'uploader': 'Local test fixture',
            'durationSeconds': 2,
            'webpageUrl': 'https://media.example/watch',
            'thumbnail': null,
            'isPlaylist': playlist,
            'formats': <Map<String, dynamic>>[
              <String, dynamic>{
                'formatId': 'muxed-720',
                'ext': 'mp4',
                'height': 720,
                'width': 1280,
                'videoCodec': 'h264',
                'audioCodec': 'aac',
                'filesize': 4,
                'hasDrm': false,
              },
              <String, dynamic>{
                'formatId': 'video-only',
                'ext': 'mp4',
                'height': 1080,
                'videoCodec': 'h264',
                'audioCodec': 'none',
              },
              <String, dynamic>{
                'formatId': 'drm',
                'ext': 'mp4',
                'height': 1080,
                'videoCodec': 'h264',
                'audioCodec': 'aac',
                'hasDrm': true,
              },
            ],
          },
        });
        if (playlist) {
          _emitTask(request, <String, dynamic>{'type': 'extraction_completed', 'sequence': 3});
        } else {
          _emitTask(request, <String, dynamic>{'type': 'extraction_completed', 'sequence': 3});
        }
        break;
      case 'enqueue':
        final file = File('$destination/fixture.mp4')..writeAsBytesSync([1, 2, 3, 4]);
        expect(file.existsSync(), isTrue);
        final taskId = request['taskId'] as String;
        _downloadSequence = 0;
        if (injectStaleEvents) {
          _emitTask(request, <String, dynamic>{
            'type': 'error',
            'sequence': 99,
            'engineSessionId': 'old-session',
            'error': <String, dynamic>{'code': 'engine_error', 'message': 'stale'},
          });
        }
        for (final stage in ['extracting', 'downloading', 'processing', 'verifying', 'publishing']) {
          _emitTask(request, <String, dynamic>{
            'type': 'stage',
            'sequence': ++_downloadSequence,
            'stage': stage,
          });
        }
        _emitTask(request, <String, dynamic>{
          'type': 'completed',
          'sequence': ++_downloadSequence,
          'verified': true,
          'outputFileName': 'fixture.mp4',
          'outputBytes': 4,
        });
        break;
      case 'cancel':
        _emitTask(request, <String, dynamic>{
          'type': 'canceled',
          'sequence': ++_downloadSequence,
        });
        break;
    }
  }

  void _emitTask(Map<String, dynamic> request, Map<String, dynamic> event) {
    emit(<String, dynamic>{
      'protocolVersion': workerProtocolVersion,
      'requestId': request['requestId'],
      'taskId': request['taskId'],
      'attemptId': request['attemptId'],
      'engineSessionId': sessionId,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      ...event,
    });
  }

  void emit(Map<String, dynamic> event) => _events.add(event);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _events.close();
  }
}
