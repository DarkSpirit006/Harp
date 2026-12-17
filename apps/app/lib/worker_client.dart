import 'dart:async';
import 'dart:convert';
import 'dart:io';

const int workerProtocolVersion = 1;

/// Desktop development adapter for the Python JSON-lines worker.
/// Android requires a Kotlin/Pigeon adapter; Process.start is not used there.
class DesktopWorkerClient {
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
    if (Platform.isAndroid || Platform.isIOS) {
      throw UnsupportedError('The native mobile engine adapter is not implemented yet.');
    }
    final script = _findWorkerScript();
    final python = Platform.environment['MEDIA_WORKER_PYTHON'] ??
        (Platform.isWindows ? 'python' : 'python3');
    final process = await Process.start(
      python,
      <String>[script],
      workingDirectory: Directory.current.path,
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

  static String _findWorkerScript() {
    final configured = Platform.environment['MEDIA_WORKER_SCRIPT'];
    if (configured != null && File(configured).existsSync()) {
      return File(configured).absolute.path;
    }
    final cwd = Directory.current.absolute;
    final candidates = <String>[
      '${cwd.path}${Platform.pathSeparator}engines${Platform.pathSeparator}desktop_worker${Platform.pathSeparator}worker.py',
      '${cwd.parent.parent.path}${Platform.pathSeparator}engines${Platform.pathSeparator}desktop_worker${Platform.pathSeparator}worker.py',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) return candidate;
    }
    throw StateError(
      'Could not locate engines/desktop_worker/worker.py. Set MEDIA_WORKER_SCRIPT to its absolute path.',
    );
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
