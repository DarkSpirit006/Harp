import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'domain/download_state_machine.dart';
import 'domain/engine_contract.dart';
import 'worker_client.dart';

enum DownloadStatus { submitting, queued, extracting, downloading, processing, verifying, publishing, completed, failed, canceled }

class DownloadTask {
  DownloadTask({
    required this.id,
    required this.attemptId,
    required this.url,
    required this.outputDirectory,
    required this.mode,
    required this.engineSessionId,
    this.formatId,
    this.audioFormat = 'mp3',
  }) : domainState = DownloadState(
          taskId: id,
          attemptId: attemptId,
          engineSessionId: engineSessionId,
        );

  final String id;
  final String attemptId;
  final String engineSessionId;
  DownloadState domainState;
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
  DownloadController({Future<DesktopWorkerTransport> Function()? workerStarter})
      : _workerStarter = workerStarter ?? DesktopWorkerClient.start;

  final Future<DesktopWorkerTransport> Function() _workerStarter;
  DesktopWorkerTransport? _worker;
  StreamSubscription<Map<String, dynamic>>? _eventSubscription;
  final List<DownloadTask> tasks = <DownloadTask>[];
  final Map<String, String> _requestToTask = <String, String>{};
  final Map<String, _PendingAnalysis> _analyses = <String, _PendingAnalysis>{};
  int _analysisGeneration = 0;
  MediaInfo? analyzedMedia;
  String? analyzedUrl;
  String? analysisMessage;
  bool isAnalyzing = false;
  Map<String, dynamic>? capabilities;
  Map<String, dynamic>? engineVersion;
  Map<String, dynamic>? engineDiagnostics;
  String? engineSessionId;
  bool isConnecting = false;
  String? connectionMessage;
  bool get isConnected => _worker != null;
  bool get canAnalyze => isConnected && capabilities?['extractInfo'] == true;
  bool get canDownload => isConnected && capabilities?['download'] == true &&
      capabilities?['mediaVerification'] == true;

  Future<void> connect() async {
    if (isConnecting || isConnected) return;
    isConnecting = true;
    connectionMessage = null;
    notifyListeners();
    try {
      final worker = await _workerStarter();
      _worker = worker;
      _eventSubscription = worker.events.listen(_onEvent);
      capabilities = await worker.waitForHandshake();
      engineSessionId = worker.engineSessionId;
      connectionMessage = capabilities?['ytDlpInstalled'] != true
          ? 'Engine connected, but the pinned yt-dlp component is unavailable.'
          : capabilities?['mediaVerification'] != true
              ? 'Analysis is available, but downloads stay disabled until the private FFprobe verifier is present.'
              : 'Private desktop engine is ready for analysis and verified downloads.';
      worker.send(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': _newId('version'),
        'command': 'version',
      });
      worker.send(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': _newId('diagnostics'),
        'command': 'diagnostics',
      });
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
    final host = uri.host.toLowerCase();
    final address = InternetAddress.tryParse(host);
    if (host == 'localhost' || host.endsWith('.localhost') ||
        address?.isLoopback == true || address?.isLinkLocal == true ||
        address?.isMulticast == true || address?.isAnyLocal == true ||
        _isPrivateIpv4(address) || _isUniqueLocalIpv6(address)) {
      return 'Local and private network addresses are not supported.';
    }
    return null;
  }

  static bool _isPrivateIpv4(InternetAddress? address) {
    if (address?.type != InternetAddressType.IPv4) return false;
    final bytes = address!.rawAddress;
    return bytes[0] == 0 || bytes[0] == 10 || bytes[0] == 127 ||
        (bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31) ||
        (bytes[0] == 192 && bytes[1] == 168) ||
        (bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127) ||
        (bytes[0] >= 224);
  }

  static bool _isUniqueLocalIpv6(InternetAddress? address) =>
      address?.type == InternetAddressType.IPv6 &&
      (address!.rawAddress.first & 0xfe) == 0xfc;

  void clearAnalysis() {
    _analysisGeneration++;
    analyzedMedia = null;
    analyzedUrl = null;
    analysisMessage = null;
    isAnalyzing = false;
    notifyListeners();
  }

  Future<MediaInfo?> analyze({
    required String url,
    required String outputDirectory,
  }) async {
    final normalizedUrl = url.trim();
    final urlError = validateUrl(normalizedUrl);
    if (urlError != null) {
      analysisMessage = urlError;
      notifyListeners();
      return null;
    }
    if (outputDirectory.trim().isEmpty || !_isAbsolutePath(outputDirectory.trim())) {
      analysisMessage = 'Choose an absolute output folder before analyzing.';
      notifyListeners();
      return null;
    }
    final worker = _worker;
    if (worker == null || !canAnalyze || engineSessionId == null) {
      analysisMessage = 'Connect the private desktop engine before analyzing a link.';
      notifyListeners();
      return null;
    }

    final generation = ++_analysisGeneration;
    analyzedMedia = null;
    analyzedUrl = null;
    analysisMessage = null;
    isAnalyzing = true;
    final taskId = _newId('analysis');
    final attemptId = _newId('attempt');
    final requestId = _newId('request');
    final pending = _PendingAnalysis(
      attemptId: attemptId,
      engineSessionId: engineSessionId!,
      sourceUrl: normalizedUrl,
    );
    _analyses[taskId] = pending;
    notifyListeners();
    try {
      worker.send(<String, dynamic>{
        'protocolVersion': workerProtocolVersion,
        'requestId': requestId,
        'command': 'extract',
        'taskId': taskId,
        'attemptId': attemptId,
        'url': normalizedUrl,
        'mode': 'video',
        'outputDirectory': outputDirectory.trim(),
      });
      final media = await pending.completer.future.timeout(const Duration(seconds: 90));
      if (generation == _analysisGeneration) {
        analyzedMedia = media;
        analyzedUrl = normalizedUrl;
        analysisMessage = null;
      }
      return media;
    } catch (error) {
      if (generation == _analysisGeneration) {
        analysisMessage = _redactEngineMessage(error.toString());
      }
      try {
        worker.send(<String, dynamic>{
          'protocolVersion': workerProtocolVersion,
          'requestId': _newId('cancel-analysis'),
          'command': 'cancel',
          'taskId': taskId,
          'attemptId': attemptId,
        });
      } catch (_) {}
      return null;
    } finally {
      _analyses.remove(taskId);
      if (generation == _analysisGeneration) isAnalyzing = false;
      notifyListeners();
    }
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
    if (mode != 'video') return 'Only video downloads are enabled in this build stage.';
    if (analyzedUrl != normalizedUrl || analyzedMedia == null) {
      return 'Analyze this link before selecting a supported format.';
    }
    final selectedFormat = analyzedMedia!.formats.where((format) =>
        format.id == formatId && !format.id.contains('+') &&
        !format.hasDrm && !format.audioOnly && !format.videoOnly);
    if (formatId == null || selectedFormat.isEmpty) {
      return 'Choose an available single-file video format. Separate audio/video streams are not supported here.';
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
      engineSessionId: engineSessionId!,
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

  void _handleAnalysisEvent(String taskId, _PendingAnalysis pending, Map<String, dynamic> event) {
    final sessionId = event['engineSessionId'];
    final attemptId = event['attemptId'];
    final sequence = event['sequence'];
    if (sessionId != pending.engineSessionId || attemptId != pending.attemptId ||
        sequence is! int || sequence <= pending.lastSequence) {
      return;
    }
    pending.lastSequence = sequence;
    switch (event['type']) {
      case 'metadata':
        final raw = event['media'];
        if (raw is! Map<String, dynamic>) {
          pending.completer.completeError(StateError('The engine returned malformed media information.'));
          _analyses.remove(taskId);
          break;
        }
        final media = _parseMediaInfo(raw, pending.sourceUrl);
        if (media.isPlaylist) {
          pending.completer.completeError(StateError(
            'Playlist links are not supported. Paste a link to one media item instead.',
          ));
          _analyses.remove(taskId);
        } else {
          pending.mediaInfo = media;
        }
        break;
      case 'extraction_completed':
        final media = pending.mediaInfo;
        if (media == null) {
          pending.completer.completeError(StateError('The engine returned no media information.'));
        } else {
          pending.completer.complete(media);
        }
        _analyses.remove(taskId);
        break;
      case 'error':
        final payload = event['error'];
        final message = payload is Map<String, dynamic>
            ? payload['message'] as String? ?? 'The engine could not analyze this link.'
            : 'The engine could not analyze this link.';
        pending.completer.completeError(StateError(_redactEngineMessage(message)));
        _analyses.remove(taskId);
        break;
      case 'canceled':
        pending.completer.completeError(StateError('Link analysis was canceled.'));
        _analyses.remove(taskId);
        break;
    }
  }

  static MediaInfo _parseMediaInfo(Map<String, dynamic> raw, String sourceUrl) {
    final formats = <MediaFormat>[];
    final rawFormats = raw['formats'];
    if (rawFormats is List) {
      for (final item in rawFormats) {
        if (item is! Map<String, dynamic>) continue;
        final id = item['formatId'];
        if (id is! String || id.isEmpty) continue;
        final exact = item['filesize'];
        final approximate = item['filesizeApprox'];
        final bytes = exact is int ? exact : approximate is int ? approximate : null;
        formats.add(MediaFormat(
          id: id,
          extension: item['ext'] as String?,
          videoCodec: item['videoCodec'] as String?,
          audioCodec: item['audioCodec'] as String?,
          width: item['width'] as int?,
          height: item['height'] as int?,
          frameRate: (item['fps'] as num?)?.toDouble(),
          language: item['language'] as String?,
          hasDrm: item['hasDrm'] == true,
          size: SizeEstimate(
            bytes: bytes,
            confidence: exact is int
                ? SizeConfidence.exact
                : approximate is int
                    ? SizeConfidence.estimated
                    : SizeConfidence.unknown,
          ),
        ));
      }
    }
    final parsedSource = Uri.tryParse(sourceUrl);
    final thumbnail = raw['thumbnail'];
    final duration = raw['durationSeconds'];
    return MediaInfo(
      title: raw['title'] as String? ?? 'Untitled media',
      formats: List<MediaFormat>.unmodifiable(formats),
      uploader: raw['uploader'] as String?,
      durationSeconds: duration is num ? duration.round() : null,
      thumbnailUri: thumbnail is String ? Uri.tryParse(thumbnail) : null,
      sourceHost: parsedSource?.host,
      isPlaylist: raw['isPlaylist'] == true,
      playlistItemCount: raw['playlistItemCount'] as int?,
      subtitles: const [],
    );
  }

  static String _redactEngineMessage(String value) => value
      .replaceAll(RegExp(r'https?://[^\s]+', caseSensitive: false), '[source URL]')
      .replaceAll(RegExp(r'(token|signature|sig|auth|key)=([^&\s]+)', caseSensitive: false), r'$1=[redacted]')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  void _onEvent(Map<String, dynamic> event) {
    final rawTaskId = event['taskId'];
    if (rawTaskId is String) {
      final analysis = _analyses[rawTaskId];
      if (analysis != null) {
        _handleAnalysisEvent(rawTaskId, analysis, event);
        notifyListeners();
        return;
      }
    }
    final taskId = event['taskId'] as String? ?? _requestToTask[event['requestId']];
    final task = taskId == null ? null : _findTask(taskId);
    if (task != null) {
      final attemptId = event['attemptId'];
      final sessionId = event['engineSessionId'];
      final sequence = event['sequence'];
      if (attemptId != task.attemptId || sessionId != task.engineSessionId ||
          sequence is! int || sequence <= task.lastSequence) {
        return;
      }
      task.lastSequence = sequence;
      final domainEvent = _domainEventFor(task, event, sequence);
      if (domainEvent != null) {
        final applied = DownloadStateMachine.apply(task.domainState, domainEvent);
        if (!applied.accepted) return;
        task.domainState = applied.state;
      }
    }
    if (event['type'] == 'accepted' && event['capabilities'] is Map<String, dynamic>) {
      capabilities = event['capabilities'] as Map<String, dynamic>;
      connectionMessage = 'Private desktop engine connected';
    } else if (event['type'] == 'engine_version' && event['engine'] is Map<String, dynamic>) {
      engineVersion = event['engine'] as Map<String, dynamic>;
    } else if (event['type'] == 'diagnostics_result' && event['diagnostics'] is Map<String, dynamic>) {
      engineDiagnostics = event['diagnostics'] as Map<String, dynamic>;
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

  DownloadEvent? _domainEventFor(DownloadTask task, Map<String, dynamic> event, int sequence) {
    final rawTime = event['timestamp'];
    final timestamp = rawTime is String ? DateTime.tryParse(rawTime) ?? DateTime.now() : DateTime.now();
    final type = event['type'];
    if (type == 'stage') {
      final phase = switch (event['stage']) {
        'extracting' => DownloadPhase.extracting,
        'downloading' => DownloadPhase.transferring,
        'processing' => DownloadPhase.processing,
        'verifying' => DownloadPhase.verifying,
        'publishing' => DownloadPhase.publishing,
        _ => null,
      };
      if (phase == null) return null;
      return DownloadEvent(
        taskId: task.id,
        attemptId: task.attemptId,
        engineSessionId: task.engineSessionId,
        sequence: sequence,
        timestamp: timestamp,
        kind: DownloadEventKind.phaseChanged,
        phase: phase,
      );
    }
    if (type == 'progress') {
      final raw = event['progress'];
      if (raw is! Map<String, dynamic>) return null;
      final fraction = raw['fraction'];
      final speed = raw['speedBytesPerSecond'];
      final eta = raw['etaSeconds'];
      return DownloadEvent(
        taskId: task.id,
        attemptId: task.attemptId,
        engineSessionId: task.engineSessionId,
        sequence: sequence,
        timestamp: timestamp,
        kind: DownloadEventKind.progress,
        progress: DownloadProgress(
          fraction: fraction is num ? fraction.toDouble() : null,
          bytesTransferred: raw['bytesDownloaded'] as int?,
          bytesTotal: raw['bytesTotal'] as int?,
          bytesPerSecond: speed is num ? speed.toDouble() : null,
          etaSeconds: eta is num ? eta.round() : null,
        ),
      );
    }
    if (type == 'completed') {
      final name = event['outputFileName'];
      final verified = event['verified'] == true && name is String &&
          _verifyPublishedOutput(task, name);
      if (!verified) {
        return DownloadEvent(
          taskId: task.id,
          attemptId: task.attemptId,
          engineSessionId: task.engineSessionId,
          sequence: sequence,
          timestamp: timestamp,
          kind: DownloadEventKind.failed,
          error: const DownloadError(
            category: DownloadErrorCategory.integrity,
            message: 'The engine did not provide a readable, verified output file.',
          ),
        );
      }
      return DownloadEvent(
        taskId: task.id,
        attemptId: task.attemptId,
        engineSessionId: task.engineSessionId,
        sequence: sequence,
        timestamp: timestamp,
        kind: DownloadEventKind.completed,
        publishedLocation: '${task.outputDirectory}${Platform.pathSeparator}$name',
      );
    }
    if (type == 'error') {
      final raw = event['error'];
      final code = raw is Map<String, dynamic> ? raw['code'] as String? : null;
      final message = raw is Map<String, dynamic>
          ? raw['message'] as String? ?? 'The media engine failed.'
          : 'The media engine failed.';
      return DownloadEvent(
        taskId: task.id,
        attemptId: task.attemptId,
        engineSessionId: task.engineSessionId,
        sequence: sequence,
        timestamp: timestamp,
        kind: DownloadEventKind.failed,
        error: DownloadError(
          category: _errorCategory(code),
          message: _redactEngineMessage(message),
          retryable: raw is Map<String, dynamic> && raw['retryable'] == true,
        ),
      );
    }
    if (type == 'canceled') {
      return DownloadEvent(
        taskId: task.id,
        attemptId: task.attemptId,
        engineSessionId: task.engineSessionId,
        sequence: sequence,
        timestamp: timestamp,
        kind: DownloadEventKind.canceled,
      );
    }
    return null;
  }

  static DownloadErrorCategory _errorCategory(String? code) => switch (code) {
        'invalid_request' || 'playlist_unsupported' => DownloadErrorCategory.invalidRequest,
        'unsupported_source' => DownloadErrorCategory.unsupportedSource,
        'extractor_error' => DownloadErrorCategory.extractorChanged,
        'authentication_required' => DownloadErrorCategory.authenticationRequired,
        'network_error' => DownloadErrorCategory.network,
        'rate_limited' => DownloadErrorCategory.throttled,
        'format_unavailable' => DownloadErrorCategory.formatUnavailable,
        'javascript_runtime_missing' => DownloadErrorCategory.javascriptRuntimeMissing,
        'media_tools_missing' => DownloadErrorCategory.mediaToolsMissing,
        'disk_full' => DownloadErrorCategory.diskSpace,
        'output_integrity' => DownloadErrorCategory.integrity,
        'staging_failed' => DownloadErrorCategory.permission,
        'publication_failed' => DownloadErrorCategory.publication,
        'engine_dependency_missing' => DownloadErrorCategory.engineUnavailable,
        _ => DownloadErrorCategory.unknown,
      };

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
    if (text.contains('Bundled Linux engine runtime')) {
      return 'The private Linux engine runtime is incomplete. Reinstall a complete Harp build or inspect engine diagnostics.';
    }
    if (text.contains('Developer engine override')) {
      return 'Developer mode requires absolute worker and interpreter paths plus HARP_DEVELOPER_ENGINE=true at build time.';
    }
    if (text.contains('private downloader engine')) {
      return 'This build has no downloader engine for the current operating system or architecture.';
    }
    if (text.contains('Could not locate') || text.contains('Failed to start') || text.contains('No such file')) {
      return 'The selected desktop engine could not be started. Check the private runtime bundle or explicit developer configuration.';
    }
    if (text.contains('yt-dlp') || text.contains('dependency')) {
      return 'The worker started, but the yt-dlp dependency is not ready.';
    }
    return text.replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r' at .*'), '').trim();
  }

  @override
  void dispose() {
    for (final pending in _analyses.values) {
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(StateError('The application was closed during analysis.'));
      }
    }
    _analyses.clear();
    _eventSubscription?.cancel();
    _worker?.close();
    super.dispose();
  }
}

class _PendingAnalysis {
  _PendingAnalysis({
    required this.attemptId,
    required this.engineSessionId,
    required this.sourceUrl,
  });

  final String attemptId;
  final String engineSessionId;
  final String sourceUrl;
  final Completer<MediaInfo> completer = Completer<MediaInfo>();
  int lastSequence = 0;
  MediaInfo? mediaInfo;
}
