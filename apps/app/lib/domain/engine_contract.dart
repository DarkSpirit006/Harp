/// Platform-neutral download engine contract and normalized media models.
///
/// Implementations own all engine-specific flags, process details, and storage
/// publication. The presentation layer should only consume these types.
enum MediaMode { video, audio }

enum SizeConfidence { exact, estimated, unknown }

enum DownloadPhase {
  queued,
  extracting,
  reviewing,
  transferring,
  processing,
  verifying,
  publishing,
  completed,
  failed,
  canceled,
}

enum DownloadEventKind {
  phaseChanged,
  metadata,
  progress,
  completed,
  failed,
  canceled,
}

enum DownloadErrorCategory {
  invalidRequest,
  unsupportedSource,
  extractorChanged,
  authenticationRequired,
  network,
  throttled,
  formatUnavailable,
  javascriptRuntimeMissing,
  mediaToolsMissing,
  diskSpace,
  permission,
  publication,
  integrity,
  canceled,
  engineUnavailable,
  engineCrashed,
  unknown,
}

class SizeEstimate {
  const SizeEstimate({required this.bytes, required this.confidence});

  final int? bytes;
  final SizeConfidence confidence;

  bool get isKnown => bytes != null && bytes! >= 0;
}

/// Safe, normalized format metadata. This deliberately has no stream URL.
class MediaFormat {
  const MediaFormat({
    required this.id,
    this.extension,
    this.videoCodec,
    this.audioCodec,
    this.width,
    this.height,
    this.frameRate,
    this.language,
    this.hasDrm = false,
    this.size = const SizeEstimate(bytes: null, confidence: SizeConfidence.unknown),
  });

  /// Opaque selector meaningful only to the engine that produced it.
  final String id;
  final String? extension;
  final String? videoCodec;
  final String? audioCodec;
  final int? width;
  final int? height;
  final double? frameRate;
  final String? language;
  final bool hasDrm;
  final SizeEstimate size;

  bool get audioOnly => videoCodec == null || videoCodec == 'none';
  bool get videoOnly => videoCodec != null && videoCodec != 'none' &&
      (audioCodec == null || audioCodec == 'none');
}

class SubtitleTrack {
  const SubtitleTrack({
    required this.id,
    required this.language,
    this.displayName,
    this.automatic = false,
  });

  final String id;
  final String language;
  final String? displayName;
  final bool automatic;
}

class MediaInfo {
  factory MediaInfo({
    required String title,
    required List<MediaFormat> formats,
    String? uploader,
    int? durationSeconds,
    Uri? thumbnailUri,
    String? sourceHost,
    bool isPlaylist = false,
    int? playlistItemCount,
    List<SubtitleTrack> subtitles = const [],
  }) =>
      MediaInfo._(
        title: title,
        formats: formats,
        uploader: uploader,
        durationSeconds: durationSeconds,
        thumbnailUri: _sanitizeThumbnail(thumbnailUri),
        sourceHost: _sanitizeHost(sourceHost),
        isPlaylist: isPlaylist,
        playlistItemCount: playlistItemCount,
        subtitles: subtitles,
      );

  const MediaInfo._({
    required this.title,
    required this.formats,
    required this.uploader,
    required this.durationSeconds,
    required this.thumbnailUri,
    required this.sourceHost,
    required this.isPlaylist,
    required this.playlistItemCount,
    required this.subtitles,
  });

  final String title;
  final String? uploader;
  final int? durationSeconds;
  /// HTTP(S) thumbnail with credentials, query, and fragment removed.
  final Uri? thumbnailUri;
  /// Host only; never retain or display a signed source URL in ordinary state.
  final String? sourceHost;
  final bool isPlaylist;
  final int? playlistItemCount;
  final List<MediaFormat> formats;
  final List<SubtitleTrack> subtitles;

  static Uri? _sanitizeThumbnail(Uri? value) {
    if (value == null ||
        !const {'http', 'https'}.contains(value.scheme.toLowerCase()) ||
        value.host.isEmpty) {
      return null;
    }
    return value.replace(userInfo: '', query: '', fragment: '');
  }

  static String? _sanitizeHost(String? value) {
    if (value == null || value.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    final host = parsed?.host ?? '';
    if (host.isNotEmpty) return host.toLowerCase();
    if (value.contains(RegExp(r'[/@?#:]')) || value.trim() != value) return null;
    return value.toLowerCase();
  }
}

class DownloadRequest {
  const DownloadRequest({
    required this.taskId,
    required this.attemptId,
    required this.mediaUri,
    required this.mode,
    required this.destination,
    this.formatId,
    this.subtitleTrackIds = const [],
    this.playlistConfirmed = false,
  });

  final String taskId;
  final String attemptId;
  final Uri mediaUri;
  final MediaMode mode;
  /// Platform-owned destination reference (path on desktop, URI on Android).
  final String destination;
  final String? formatId;
  final List<String> subtitleTrackIds;
  final bool playlistConfirmed;
}

class DownloadProgress {
  const DownloadProgress({
    this.fraction,
    this.bytesTransferred,
    this.bytesTotal,
    this.bytesPerSecond,
    this.etaSeconds,
  });

  /// Null means unknown; completion is not inferred from a value of 1.0.
  final double? fraction;
  final int? bytesTransferred;
  final int? bytesTotal;
  final double? bytesPerSecond;
  final int? etaSeconds;
}

class DownloadError {
  const DownloadError({
    required this.category,
    required this.message,
    this.retryable = false,
  });

  final DownloadErrorCategory category;
  final String message;
  final bool retryable;
}

class DownloadEvent {
  const DownloadEvent({
    required this.taskId,
    required this.attemptId,
    required this.engineSessionId,
    required this.sequence,
    required this.timestamp,
    required this.kind,
    this.phase,
    this.mediaInfo,
    this.progress,
    this.error,
    this.publishedLocation,
  });

  final String taskId;
  final String attemptId;
  final String engineSessionId;
  final int sequence;
  final DateTime timestamp;
  final DownloadEventKind kind;
  final DownloadPhase? phase;
  final MediaInfo? mediaInfo;
  final DownloadProgress? progress;
  final DownloadError? error;
  final String? publishedLocation;
}

class EngineCapabilities {
  const EngineCapabilities({
    required this.analyze,
    required this.download,
    required this.formatSelection,
    required this.subtitles,
    required this.playlists,
    required this.pause,
    required this.resume,
    required this.cancel,
    required this.maxConcurrentTasks,
  });

  final bool analyze;
  final bool download;
  final bool formatSelection;
  final bool subtitles;
  final bool playlists;
  /// True only when pause has real, documented transfer semantics.
  final bool pause;
  final bool resume;
  final bool cancel;
  final int maxConcurrentTasks;
}

class EngineVersion {
  const EngineVersion({required this.adapter, this.engine, this.runtime});

  final String adapter;
  final String? engine;
  final String? runtime;
}

class EngineDiagnostics {
  const EngineDiagnostics({
    required this.ready,
    required this.summary,
    this.details = const {},
  });

  final bool ready;
  final String summary;
  /// Redacted, bounded, non-secret diagnostic values only.
  final Map<String, String> details;
}

class EngineReadiness {
  const EngineReadiness({required this.ready, required this.message});

  final bool ready;
  final String message;
}

class MediaAnalysis {
  const MediaAnalysis({required this.mediaInfo});

  final MediaInfo mediaInfo;
}

abstract interface class DownloadEngine {
  String get sessionId;
  Stream<DownloadEvent> get events;

  Future<EngineReadiness> readiness();
  Future<EngineCapabilities> capabilities();
  Future<EngineVersion> version();
  Future<EngineDiagnostics> diagnostics();
  Future<MediaAnalysis> analyze(Uri mediaUri);
  Future<void> enqueue(DownloadRequest request);
  Future<void> cancel(String taskId, String attemptId);
  Future<void> shutdown();
}
