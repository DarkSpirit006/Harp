import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';

const int workerProtocolVersion = 1;
const bool _developerEngineEnabled = bool.fromEnvironment('HARP_DEVELOPER_ENGINE');

abstract interface class DesktopWorkerTransport {
  Stream<Map<String, dynamic>> get events;
  String? get engineSessionId;
  Future<int> get exitCode;
  Future<Map<String, dynamic>> waitForHandshake({Duration timeout = const Duration(seconds: 5)});
  void send(Map<String, dynamic> request);
  Future<void> close();
}

/// Linux adapter for the private Python JSON-lines worker. A developer override
/// is available only when explicitly enabled at compile time in non-release mode.
class DesktopWorkerClient implements DesktopWorkerTransport {
  DesktopWorkerClient._(this._process);

  final Process _process;
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _handshake = Completer<Map<String, dynamic>>();
  late final StreamSubscription<String> _stdoutSubscription;
  late final StreamSubscription<String> _stderrSubscription;
  late final Future<int> _exitCode;
  bool _closed = false;
  String? engineSessionId;

  Stream<Map<String, dynamic>> get events => _events.stream;
  Future<int> get exitCode => _exitCode;

  static Future<DesktopWorkerClient> start() async {
    if (!Platform.isLinux) {
      throw UnsupportedError('The private downloader engine is currently built only for Linux x64.');
    }
    if (Abi.current() != Abi.linuxX64) {
      throw UnsupportedError('The private downloader engine requires Linux x64.');
    }
    if (!kReleaseMode && _developerEngineEnabled) {
      return _startDeveloperEngine();
    }
    return _startPackagedLinuxEngine();
  }

  static Future<DesktopWorkerClient> _startPackagedLinuxEngine() async {
    final executable = File(Platform.resolvedExecutable).absolute;
    final bundle = executable.parent;
    final runtime = Directory('${bundle.path}/data/engine/linux-x64');
    final pythonRoot = Directory('${runtime.path}/python/install');
    final python = File('${pythonRoot.path}/bin/python3.11');
    final script = File('${runtime.path}/worker.py');
    final deno = File('${runtime.path}/bin/deno');
    final ffmpeg = File('${runtime.path}/bin/ffmpeg');
    final ffprobe = File('${runtime.path}/bin/ffprobe');
    final manifest = File('${runtime.path}/engine-manifest.json');
    for (final required in <File>[python, script, deno, ffmpeg, ffprobe, manifest]) {
      if (!required.existsSync()) {
        throw StateError('Bundled Linux engine runtime is incomplete: ${required.uri.pathSegments.last} is missing.');
      }
    }
    for (final executableFile in <File>[python, deno, ffmpeg, ffprobe]) {
      if (!await _isExecutable(executableFile)) {
        throw StateError('Bundled Linux engine runtime has a non-executable component: ${executableFile.uri.pathSegments.last}.');
      }
    }
    final dataHome = Platform.environment['XDG_DATA_HOME'] ??
        '${Platform.environment['HOME'] ?? Directory.systemTemp.path}/.local/share';
    final appHome = Directory('$dataHome/harp');
    await appHome.create(recursive: true);
    final environment = <String, String>{
      'PATH': '${runtime.path}/bin',
      'HOME': appHome.path,
      'LANG': Platform.environment['LANG'] ?? 'C.UTF-8',
      'PYTHONHOME': pythonRoot.path,
      'PYTHONPATH': '${pythonRoot.path}/lib/python3.11/site-packages',
      'PYTHONNOUSERSITE': '1',
      'HARP_DENO_PATH': deno.path,
      'HARP_FFMPEG_PATH': ffmpeg.path,
      'HARP_FFPROBE_PATH': ffprobe.path,
    };
    return _launch(python.path, script.path, runtime.path, environment);
  }

  static Future<bool> _isExecutable(File file) async {
    try {
      final stat = await file.stat();
      return stat.type == FileSystemEntityType.file && (stat.mode & 0x49) != 0;
    } on FileSystemException {
      return false;
    }
  }

  static Future<DesktopWorkerClient> _startDeveloperEngine() async {
    final python = Platform.environment['MEDIA_WORKER_PYTHON'];
    final script = Platform.environment['MEDIA_WORKER_SCRIPT'];
    if (python == null || script == null || !python.startsWith('/') || !script.startsWith('/')) {
      throw StateError(
        'Developer engine override requires absolute MEDIA_WORKER_PYTHON and MEDIA_WORKER_SCRIPT paths.',
      );
    }
    if (!File(python).existsSync() || !File(script).existsSync()) {
      throw StateError('Developer engine override points to a missing interpreter or worker script.');
    }
    final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
    final environment = <String, String>{
      'PATH': '${File(python).parent.path}:/usr/bin:/bin',
      'HOME': home,
      'LANG': Platform.environment['LANG'] ?? 'C.UTF-8',
      'PYTHONNOUSERSITE': '1',
      'HARP_DENO_PATH': Platform.environment['HARP_DENO_PATH'] ?? '',
      'HARP_FFMPEG_PATH': Platform.environment['HARP_FFMPEG_PATH'] ?? '',
      'HARP_FFPROBE_PATH': Platform.environment['HARP_FFPROBE_PATH'] ?? '',
    };
    return _launch(python, script, File(script).parent.path, environment);
  }

  static Future<DesktopWorkerClient> _launch(
    String python,
    String script,
    String workingDirectory,
    Map<String, String> environment,
  ) async {
    final process = await Process.start(
      python,
      <String>[script],
      workingDirectory: workingDirectory,
      environment: environment,
      includeParentEnvironment: false,
      runInShell: false,
      mode: ProcessStartMode.normal,
    );
    final client = DesktopWorkerClient._(process);
    client._listen();
    client._exitCode = process.exitCode;
    client._write(<String, dynamic>{
      'protocolVersion': workerProtocolVersion,
      'requestId': 'hello-${DateTime.now().microsecondsSinceEpoch}',
      'command': 'hello',
    });
    return client;
  }

  void _listen() {
    _stdoutSubscription = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
      try {
        final decoded = jsonDecode(line);
        if (decoded is! Map<String, dynamic>) return;
        if (decoded['protocolVersion'] != workerProtocolVersion) {
          _events.add(<String, dynamic>{
            'type': 'client_error',
            'message': 'Worker protocol version mismatch.',
          });
          return;
        }
        if (!_handshake.isCompleted && decoded['type'] == 'accepted' &&
            decoded['capabilities'] is Map<String, dynamic>) {
          engineSessionId = decoded['engineSessionId'] as String?;
          _handshake.complete(decoded['capabilities'] as Map<String, dynamic>);
        }
        _events.add(decoded);
      } on FormatException {
        _events.add(<String, dynamic>{
          'type': 'client_error',
          'message': 'Worker returned malformed JSON.',
        });
      }
    }, onError: (Object error) {
      _events.add(<String, dynamic>{
        'type': 'client_error',
        'message': 'Could not read worker output.',
      });
    });

    // Drain stderr so a noisy subprocess cannot block on a full pipe. Do not
    // forward arbitrary engine text into the UI or protocol log.
    _stderrSubscription = _process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((_) {}, onError: (_) {});

    _process.exitCode.then((code) {
      if (!_handshake.isCompleted) {
        _handshake.completeError(
          StateError('Desktop worker exited before its protocol handshake (code $code).'),
        );
      }
      _events.add(<String, dynamic>{'type': 'worker_exit', 'exitCode': code});
    });
  }

  Future<Map<String, dynamic>> waitForHandshake({Duration timeout = const Duration(seconds: 5)}) {
    return _handshake.future.timeout(timeout);
  }

  void send(Map<String, dynamic> request) {
    if (_closed) throw StateError('Worker client is closed.');
    _write(request);
  }

  void _write(Map<String, dynamic> request) {
    _process.stdin.writeln(jsonEncode(request));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      _process.stdin.writeln(jsonEncode(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': 'shutdown-${DateTime.now().microsecondsSinceEpoch}',
        'command': 'shutdown',
      }));
      await _process.stdin.flush().timeout(const Duration(milliseconds: 300));
      await _process.exitCode.timeout(const Duration(seconds: 2));
    } catch (_) {
      _process.kill();
    }
    await _stdoutSubscription.cancel();
    await _stderrSubscription.cancel();
    await _events.close();
  }
}
