import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'worker_client.dart';

enum DownloadStatus { submitting, queued, extracting, downloading, processing, verifying, publishing, completed, failed, canceled }

class DownloadTask {
  DownloadTask({
    required this.id,
    required this.attemptId,
    required this.url,
    required this.outputDirectory,
    required this.mode,
    this.formatId,
    this.audioFormat = 'mp3',
  });

  final String id;
  final String attemptId;
  int lastSequence = 0;
  final String url;
  final String outputDirectory;
  final String mode;
  final String? formatId;
  final String audioFormat;
  String? title;
  String? error;
  DownloadStatus status = DownloadStatus.submitting;
  double? progress;
  int? bytesDownloaded;
  int? bytesTotal;
  double? speedBytesPerSecond;
  int? etaSeconds;
  String? stage;

  String get displayTitle => title ?? _hostLabel(url);
  String get displaySource => _hostLabel(url);

  static String _hostLabel(String value) {
    try {
      return Uri.parse(value).host.isEmpty ? value : Uri.parse(value).host;
    } catch (_) {
      return value;
    }
  }
}

class DownloadController extends ChangeNotifier {
  DesktopWorkerClient? _worker;
  StreamSubscription<Map<String, dynamic>>? _eventSubscription;
  final List<DownloadTask> tasks = <DownloadTask>[];
  final Map<String, String> _requestToTask = <String, String>{};
  Map<String, dynamic>? capabilities;
  String? engineSessionId;
  bool isConnecting = false;
  String? connectionMessage;
  bool get isConnected => _worker != null;
  bool get canDownload => isConnected && capabilities?['ytDlpInstalled'] == true;

  Future<void> connect() async {
    if (isConnecting || isConnected) return;
    isConnecting = true;
    connectionMessage = null;
    notifyListeners();
    try {
      final worker = await DesktopWorkerClient.start();
      _worker = worker;
      _eventSubscription = worker.events.listen(_onEvent);
      capabilities = await worker.waitForHandshake();
      engineSessionId = worker.engineSessionId;
      connectionMessage = capabilities?['ytDlpInstalled'] == true
          ? 'Desktop worker and yt-dlp are ready.'
          : 'Worker connected, but yt-dlp is not installed in its Python environment.';
    } catch (error) {
      final worker = _worker;
      _worker = null;
      await _eventSubscription?.cancel();
      _eventSubscription = null;
      if (worker != null) await worker.close();
      connectionMessage = _safeConnectionError(error);
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  String? validateUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty ||
        !const <String>{'http', 'https'}.contains(uri.scheme.toLowerCase())) {
      return 'Enter a complete http or https URL.';
    }
    if (uri.userInfo.isNotEmpty) return 'Remove embedded username/password from the URL.';
    return null;
  }

  Future<String?> enqueue({
    required String url,
    required String outputDirectory,
    required String mode,
    String? formatId,
    String audioFormat = 'mp3',
  }) async {
    final normalizedUrl = url.trim();
    final urlError = validateUrl(normalizedUrl);
    if (urlError != null) return urlError;
    if (outputDirectory.trim().isEmpty || !_isAbsolutePath(outputDirectory.trim())) {
      return 'Choose an absolute output folder path.';
    }
    final worker = _worker;
    if (worker == null) return 'Connect the desktop engine before adding a download.';
    if (!canDownload) return 'The desktop engine is not ready for media downloads.';
    if (mode == 'audio' && capabilities?['audioExtraction'] != true) {
      return 'Audio extraction is unavailable because no explicit FFmpeg runtime is configured.';
    }
    if ((formatId?.contains('+') ?? false) && capabilities?['ffmpegConfigured'] != true) {
      return 'Combined video and audio formats are unavailable without app-managed FFmpeg.';
    }

    final id = _newId('task');
    final attemptId = _newId('attempt');
    final requestId = _newId('request');
    final task = DownloadTask(
      id: id,
      attemptId: attemptId,
      url: normalizedUrl,
      outputDirectory: outputDirectory.trim(),
      mode: mode,
      formatId: formatId?.trim().isEmpty == true ? null : formatId?.trim(),
      audioFormat: audioFormat,
    );
    tasks.insert(0, task);
    _requestToTask[requestId] = id;
    notifyListeners();
    try {
      worker.send(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': requestId,
        'command': 'enqueue',
        'taskId': id,
        'attemptId': attemptId,
        'url': normalizedUrl,
        'mode': mode,
        'outputDirectory': outputDirectory.trim(),
        if (task.formatId != null) 'formatId': task.formatId,
        if (mode == 'audio') 'audioFormat': audioFormat,
      });
    } catch (error) {
      task.status = DownloadStatus.failed;
      task.error = _safeConnectionError(error);
      notifyListeners();
      return task.error;
    }
    return null;
  }

  Future<void> cancel(String taskId) async {
    final worker = _worker;
    if (worker == null) return;
    final task = _findTask(taskId);
    if (task == null || <DownloadStatus>{DownloadStatus.completed, DownloadStatus.failed, DownloadStatus.canceled}.contains(task.status)) return;
    try {
      worker.send(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': _newId('cancel'),
        'command': 'cancel',
        'taskId': taskId,
        'attemptId': task.attemptId,
      });
    } catch (_) {
      // A worker exit event will update the task state if applicable.
    }
  }

  void _onEvent(Map<String, dynamic> event) {
    final taskId = event['taskId'] as String? ?? _requestToTask[event['requestId']];
    final task = taskId == null ? null : _findTask(taskId);
    if (task != null) {
      final attemptId = event['attemptId'];
      final sessionId = event['engineSessionId'];
      final sequence = event['sequence'];
      if ((attemptId != null && attemptId != task.attemptId) ||
          (sessionId != null && engineSessionId != null && sessionId != engineSessionId) ||
          (sequence != null && sequence is! int) ||
          (sequence is int && sequence <= task.lastSequence)) {
        return;
      }
      if (sequence is int) task.lastSequence = sequence;
    }
    if (event['type'] == 'accepted' && event['capabilities'] is Map<String, dynamic>) {
      capabilities = event['capabilities'] as Map<String, dynamic>;
      connectionMessage = 'Desktop engine connected';
    }
    if (task != null) {
      switch (event['type']) {
        case 'accepted':
          task.status = DownloadStatus.queued;
          break;
        case 'stage':
          task.stage = event['stage'] as String?;
          task.status = switch (task.stage) {
            'extracting' => DownloadStatus.extracting,
            'downloading' => DownloadStatus.downloading,
            'processing' => DownloadStatus.processing,
            'verifying' => DownloadStatus.verifying,
            'publishing' => DownloadStatus.publishing,
            _ => task.status,
          };
          if (event['title'] is String && (event['title'] as String).isNotEmpty) {
            task.title = event['title'] as String;
          }
          break;
        case 'progress':
          final progress = event['progress'];
          if (progress is Map<String, dynamic>) {
            task.status = DownloadStatus.downloading;
            task.progress = (progress['fraction'] as num?)?.toDouble();
            task.bytesDownloaded = progress['bytesDownloaded'] as int?;
            task.bytesTotal = progress['bytesTotal'] as int?;
            task.speedBytesPerSecond = (progress['speedBytesPerSecond'] as num?)?.toDouble();
            task.etaSeconds = progress['etaSeconds'] as int?;
          }
          break;
        case 'metadata':
          final media = event['media'];
          if (media is Map<String, dynamic>) task.title = media['title'] as String?;
          break;
        case 'completed':
          final outputFileName = event['outputFileName'];
          if (event['verified'] != true || outputFileName is! String ||
              !_verifyPublishedOutput(task, outputFileName)) {
            task.status = DownloadStatus.failed;
            task.error = 'The worker did not provide a readable, verified output file.';
            task.stage = 'output verification failed';
            break;
          }
          task.status = DownloadStatus.completed;
          task.progress = 1;
          task.stage = 'verified and published';
          break;
        case 'canceled':
          task.status = DownloadStatus.canceled;
          break;
        case 'error':
          task.status = DownloadStatus.failed;
          final error = event['error'];
          task.error = error is Map<String, dynamic>
              ? (error['message'] as String? ?? 'The engine reported an error.')
              : 'The engine reported an error.';
          break;
        case 'control_result':
          if (event['result'] == 'cancel_requested') task.stage = 'cancel requested';
          break;
      }
    }
    if (event['type'] == 'worker_exit') {
      final code = event['exitCode'];
      connectionMessage = 'Desktop engine stopped (exit $code)';
      _worker = null;
      for (final item in tasks.where((item) => !<DownloadStatus>{
        DownloadStatus.completed,
        DownloadStatus.failed,
        DownloadStatus.canceled,
      }.contains(item.status))) {
        item.status = DownloadStatus.failed;
        item.error = 'The worker stopped unexpectedly. Re-add the task to retry.';
      }
    } else if (event['type'] == 'client_error') {
      connectionMessage = event['message'] as String? ?? 'Desktop engine protocol error.';
    }
    notifyListeners();
  }

  DownloadTask? _findTask(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  static bool _verifyPublishedOutput(DownloadTask task, String outputFileName) {
    if (outputFileName.isEmpty || outputFileName == '.' || outputFileName == '..' ||
        outputFileName.contains('/') || outputFileName.contains('\\')) {
      return false;
    }
    final separator = Platform.pathSeparator;
    final file = File('${task.outputDirectory}$separator$outputFileName');
    try {
      if (FileSystemEntity.typeSync(file.path, followLinks: false) != FileSystemEntityType.file ||
          file.lengthSync() <= 0) {
        return false;
      }
      final handle = file.openSync(mode: FileMode.read);
      try {
        return handle.readByteSync() >= 0;
      } finally {
        handle.closeSync();
      }
    } on FileSystemException {
      return false;
    }
  }

  static bool _isAbsolutePath(String path) {
    if (Platform.isWindows) {
      return RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) || path.startsWith(r'\\');
    }
    return path.startsWith('/');
  }

  static String _newId(String prefix) {
    final random = Random.secure().nextInt(1 << 32).toRadixString(16);
    return '$prefix-${DateTime.now().microsecondsSinceEpoch}-$random';
  }

  static String _safeConnectionError(Object error) {
    final text = error.toString();
    if (Platform.isAndroid || Platform.isIOS) {
      return 'The Flutter screen is present, but the native Android download engine is not implemented yet.';
    }
    if (text.contains('Could not locate engines/desktop_worker/worker.py')) {
      return 'Worker script not found. Open the app from the project root or configure MEDIA_WORKER_SCRIPT.';
    }
    if (text.contains('Failed to start') || text.contains('No such file')) {
      return 'Python was not found. Install Python 3.11+ or set MEDIA_WORKER_PYTHON.';
    }
    if (text.contains('yt-dlp') || text.contains('dependency')) {
      return 'The worker started, but the yt-dlp dependency is not ready.';
    }
    return text.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r' at .*'), '').trim();
  }

  @override
  void dispose() {
    _eventSubscription?.cancel();
    _worker?.close();
    super.dispose();
  }
}
