import 'dart:io';

import 'package:flutter/material.dart';

import 'domain/engine_contract.dart';
import 'download_controller.dart';

const _accent = Color(0xFF8374F7);
const _muted = Color(0xFF777581);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MediaDownloaderApp());
}

class MediaDownloaderApp extends StatefulWidget {
  const MediaDownloaderApp({super.key, this.autoConnect = true});

  final bool autoConnect;

  @override
  State<MediaDownloaderApp> createState() => _MediaDownloaderAppState();
}

class _MediaDownloaderAppState extends State<MediaDownloaderApp> {
  late final DownloadController controller;

  @override
  void initState() {
    super.initState();
    controller = DownloadController();
    if (widget.autoConnect) {
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.connect());
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(seedColor: _accent, brightness: Brightness.light);
    final darkScheme = ColorScheme.fromSeed(seedColor: _accent, brightness: Brightness.dark);
    return MaterialApp(
      title: 'Harp',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF7F7FA),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7F7FA), elevation: 0),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE9E8EF))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _accent, width: 1.4)),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFFECEBF1))),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF111117),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFF111117), elevation: 0),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1B1A22),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF302E39))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _accent, width: 1.4)),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF191820),
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Color(0xFF302E39))),
        ),
      ),
      home: AppShell(controller: controller),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({required this.controller, super.key});
  final DownloadController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 980;
    const destinations = <_Destination>[
      _Destination('Queue', Icons.layers_rounded),
      _Destination('History', Icons.history_rounded),
      _Destination('Settings', Icons.tune_rounded),
    ];
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final content = switch (selectedIndex) {
          1 => HistoryPage(controller: widget.controller),
          2 => SettingsPage(controller: widget.controller),
          _ => QueuePage(controller: widget.controller),
        };
        return Scaffold(
          appBar: AppBar(
            titleSpacing: isDesktop ? 28 : 20,
            title: Row(
              children: [
                if (!isDesktop) ...[
                  const _BrandMark(size: 30),
                  const SizedBox(width: 10),
                ],
                Text(destinations[selectedIndex].label, style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            actions: [
              _EnginePill(controller: widget.controller),
              const SizedBox(width: 18),
            ],
          ),
          body: Row(
            children: [
              if (isDesktop) _Sidebar(
                selectedIndex: selectedIndex,
                onSelect: (index) => setState(() => selectedIndex = index),
                controller: widget.controller,
              ),
              Expanded(child: content),
            ],
          ),
          bottomNavigationBar: isDesktop ? null : NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: (index) => setState(() => selectedIndex = index),
            destinations: [
              for (final destination in destinations)
                NavigationDestination(icon: Icon(destination.icon), label: destination.label),
            ],
          ),
        );
      },
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selectedIndex, required this.onSelect, required this.controller});
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final DownloadController controller;

  @override
  Widget build(BuildContext context) {
    const destinations = <_Destination>[
      _Destination('Queue', Icons.layers_rounded),
      _Destination('History', Icons.history_rounded),
      _Destination('Settings', Icons.tune_rounded),
    ];
    final theme = Theme.of(context);
    return Container(
      width: 248,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 20, 30),
            child: Row(children: [
              const _BrandMark(size: 38),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Harp', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                Text('Private by design', style: theme.textTheme.labelSmall?.copyWith(color: _muted)),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text('WORKSPACE', style: theme.textTheme.labelSmall?.copyWith(color: _muted, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < destinations.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: _NavButton(
                destination: destinations[i],
                selected: selectedIndex == i,
                onTap: () => onSelect(i),
              ),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: _EngineCard(controller: controller, compact: true),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.destination, required this.selected, required this.onTap});
  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return ListTile(
      selected: selected,
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      selectedTileColor: color.primary.withValues(alpha: 0.10),
      leading: Icon(destination.icon, size: 20, color: selected ? color.primary : _muted),
      title: Text(destination.label, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? color.primary : null)),
      minLeadingWidth: 20,
      dense: true,
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: CustomPaint(
        painter: _HarpMarkPainter(
          color: Theme.of(context).colorScheme.onPrimaryContainer,
        ),
        child: const Semantics(label: 'Harp symbol', child: SizedBox.expand()),
      ),
    ),
  );
}

/// Small original vector mark; no third-party imagery or fonts are bundled.
class _HarpMarkPainter extends CustomPainter {
  const _HarpMarkPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 40;
    final origin = Offset((size.width - 40 * scale) / 2, (size.height - 40 * scale) / 2);
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final frame = Path()
      ..moveTo(11, 32)
      ..cubicTo(13, 27, 13, 19, 16, 10)
      ..cubicTo(17, 7, 20, 6, 26, 7)
      ..lineTo(29, 8)
      ..cubicTo(26, 15, 26, 23, 29, 32)
      ..moveTo(11, 32)
      ..quadraticBezierTo(20, 35, 29, 32);
    canvas.drawPath(frame, stroke);
    for (var i = 0; i < 5; i++) {
      final x = 16.5 + i * 2.45;
      final top = 11.0 + i * 0.24;
      canvas.drawLine(Offset(x, top), Offset(x + 0.15, 31 - i * 0.08), stroke);
    }
    canvas.drawCircle(const Offset(11, 32), 1.6, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HarpMarkPainter oldDelegate) => oldDelegate.color != color;
}

class _EnginePill extends StatelessWidget {
  const _EnginePill({required this.controller});
  final DownloadController controller;
  @override
  Widget build(BuildContext context) {
    final connected = controller.canDownload;
    final workerConnected = controller.isConnected;
    final color = connected ? const Color(0xFF238A62) : Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(connected ? 'Engine ready' : controller.isConnecting ? 'Connecting' : workerConnected ? 'Engine unavailable' : 'Engine offline', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class QueuePage extends StatelessWidget {
  const QueuePage({required this.controller, super.key});
  final DownloadController controller;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          padding: EdgeInsets.fromLTRB(width < 600 ? 18 : 36, 16, width < 600 ? 18 : 36, 40),
          children: [
            Text('Your media, organized.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8)),
            const SizedBox(height: 7),
            Text('Add a link, choose a destination, and keep the work on this device.', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: _muted)),
            const SizedBox(height: 24),
            if (!controller.canDownload)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: _ConnectionBanner(controller: controller),
              ),
            DownloadComposer(controller: controller),
            const SizedBox(height: 30),
            Row(children: [
              Text('Download queue', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              _CountBadge(count: controller.tasks.where((t) => t.status != DownloadStatus.completed && t.status != DownloadStatus.failed && t.status != DownloadStatus.canceled).length),
              const Spacer(),
              if (controller.tasks.isNotEmpty)
                Text('${controller.tasks.length} total', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: _muted)),
            ]),
            const SizedBox(height: 14),
            if (controller.tasks.isEmpty)
              const _EmptyQueue()
            else
              ...controller.tasks.map((task) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DownloadTaskCard(task: task, onCancel: () => controller.cancel(task.id)),
              )),
          ],
        ),
      ),
    );
  }
}

class DownloadComposer extends StatefulWidget {
  const DownloadComposer({required this.controller, super.key});
  final DownloadController controller;
  @override
  State<DownloadComposer> createState() => _DownloadComposerState();
}

class _DownloadComposerState extends State<DownloadComposer> {
  late final TextEditingController _urlController;
  late final TextEditingController _outputController;
  String? _selectedFormatId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController();
    _outputController = TextEditingController(text: _defaultOutputDirectory());
  }

  @override
  void dispose() {
    _urlController.dispose();
    _outputController.dispose();
    super.dispose();
  }

  static String _defaultOutputDirectory() {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.current.path;
    return '$home${Platform.pathSeparator}Downloads';
  }

  List<MediaFormat> _supportedFormats(MediaInfo? media) {
    final formats = media?.formats
            .where((format) => !format.id.contains('+') && !format.hasDrm && !format.audioOnly && !format.videoOnly)
            .toList() ??
        <MediaFormat>[];
    formats.sort((left, right) => (right.height ?? 0).compareTo(left.height ?? 0));
    return List<MediaFormat>.unmodifiable(formats);
  }

  Future<void> _analyze() async {
    if (widget.controller.isAnalyzing) return;
    final media = await widget.controller.analyze(
      url: _urlController.text,
      outputDirectory: _outputController.text,
    );
    if (!mounted) return;
    final options = _supportedFormats(media);
    setState(() => _selectedFormatId = options.isEmpty ? null : options.first.id);
    if (media == null && widget.controller.analysisMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.controller.analysisMessage!)),
      );
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final error = await widget.controller.enqueue(
      url: _urlController.text,
      outputDirectory: _outputController.text,
      mode: 'video',
      formatId: _selectedFormatId,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    } else {
      _urlController.clear();
      _selectedFormatId = null;
      widget.controller.clearAnalysis();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to this session’s queue.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reviewed = widget.controller.analyzedMedia != null &&
        widget.controller.analyzedUrl == _urlController.text.trim();
    final available = _supportedFormats(widget.controller.analyzedMedia);
    final canEnqueue = reviewed && available.any((format) => format.id == _selectedFormatId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: _accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.add_link_rounded, color: _accent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Add a download', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text('The local engine contacts the source site; Harp has no cloud queue.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
            ])),
          ]),
          const SizedBox(height: 20),
          TextField(
            controller: _urlController,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Media URL',
              hintText: 'https://…',
              prefixIcon: Icon(Icons.link_rounded),
            ),
            onChanged: (value) {
              if (widget.controller.analyzedUrl != null &&
                  widget.controller.analyzedUrl != value.trim()) {
                _selectedFormatId = null;
                widget.controller.clearAnalysis();
              }
            },
            onSubmitted: (_) => _analyze(),
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: widget.controller.canAnalyze && !widget.controller.isAnalyzing ? _analyze : null,
              icon: widget.controller.isAnalyzing
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.manage_search_rounded),
              label: Text(widget.controller.isAnalyzing ? 'Analyzing…' : 'Analyze link'),
            ),
          ),
          if (widget.controller.analysisMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              widget.controller.analysisMessage!,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
          ],
          if (widget.controller.analyzedMedia case final media?) ...[
            const SizedBox(height: 14),
            _MediaReviewCard(
              media: media,
              formats: _supportedFormats(media),
              selectedFormatId: _selectedFormatId,
              onFormatSelected: (value) => setState(() => _selectedFormatId = value),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _outputController,
            decoration: const InputDecoration(labelText: 'Save to folder', prefixIcon: Icon(Icons.folder_outlined)),
          ),
          const SizedBox(height: 17),
          Row(children: [
            const Icon(Icons.info_outline_rounded, size: 16, color: _muted),
            const SizedBox(width: 7),
            Expanded(child: Text(
              'Queue and history are session-only; they clear when Harp closes.',
              style: theme.textTheme.bodySmall?.copyWith(color: _muted),
            )),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _submitting || !widget.controller.canDownload || !canEnqueue ? null : _submit,
              icon: _submitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.arrow_downward_rounded, size: 18),
              label: Text(_submitting ? 'Adding…' : 'Download'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _MediaReviewCard extends StatelessWidget {
  const _MediaReviewCard({
    required this.media,
    required this.formats,
    required this.selectedFormatId,
    required this.onFormatSelected,
  });

  final MediaInfo media;
  final List<MediaFormat> formats;
  final String? selectedFormatId;
  final ValueChanged<String?> onFormatSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = media.durationSeconds == null ? null : _duration(media.durationSeconds!);
    final details = <String>[
      if (media.uploader?.isNotEmpty == true) media.uploader!,
      if (duration != null) duration,
      '${formats.length} supported format${formats.length == 1 ? '' : 's'}',
    ];
    return Card(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(media.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(details.join(' · '), style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
          const SizedBox(height: 12),
          if (formats.isEmpty)
            Text(
              'No DRM-free single-file video format is available. This build does not merge separate audio and video streams.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            )
          else
            DropdownButtonFormField<String>(
              key: ValueKey(formats.map((format) => format.id).join('|')),
              initialValue: formats.any((format) => format.id == selectedFormatId)
                  ? selectedFormatId
                  : formats.first.id,
              decoration: const InputDecoration(
                labelText: 'Available video format',
                prefixIcon: Icon(Icons.high_quality_outlined),
              ),
              items: [
                for (final format in formats)
                  DropdownMenuItem(
                    value: format.id,
                    child: Text(_formatLabel(format), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onFormatSelected,
            ),
        ]),
      ),
    );
  }

  static String _formatLabel(MediaFormat format) {
    final parts = <String>[
      if (format.height != null) '${format.height}p',
      if (format.width != null && format.height != null) '${format.width}×${format.height}',
      if (format.extension?.isNotEmpty == true) format.extension!.toUpperCase(),
      if (format.size.bytes != null) _bytes(format.size.bytes!),
    ];
    return parts.isEmpty ? 'Video format' : parts.join(' · ');
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.controller});
  final DownloadController controller;
  @override
  Widget build(BuildContext context) {
    final connected = controller.canDownload;
    final workerConnected = controller.isConnected;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(children: [
        Icon(connected ? Icons.check_circle_outline : Icons.info_outline_rounded, color: connected ? Colors.green : _accent),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(connected ? 'Verified download engine ready' : workerConnected ? 'Engine connected; downloads unavailable' : 'Private desktop engine is not connected', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(controller.connectionMessage ?? 'Install a complete private Linux engine bundle to enable analysis and downloads.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
        ])),
        if (!workerConnected)
          OutlinedButton(
            onPressed: controller.isConnecting ? null : controller.connect,
            child: Text(controller.isConnecting ? 'Connecting…' : 'Connect'),
          ),
      ]),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: _accent.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(20)),
    child: Text('$count', style: const TextStyle(color: _accent, fontWeight: FontWeight.w800, fontSize: 12)),
  );
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 42, horizontal: 24),
      child: Column(children: [
        Container(width: 64, height: 64, decoration: BoxDecoration(color: _accent.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.inbox_rounded, color: _accent, size: 30)),
        const SizedBox(height: 14),
        Text('Nothing in the queue yet', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Paste a link above to start a local download.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: _muted)),
      ]),
    ),
  );
}

class DownloadTaskCard extends StatelessWidget {
  const DownloadTaskCard({required this.task, required this.onCancel, super.key});
  final DownloadTask task;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = <DownloadStatus>{DownloadStatus.submitting, DownloadStatus.queued, DownloadStatus.extracting, DownloadStatus.downloading, DownloadStatus.processing, DownloadStatus.verifying, DownloadStatus.publishing}.contains(task.status);
    final isFailed = task.status == DownloadStatus.failed;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 42, height: 42, decoration: BoxDecoration(color: _accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(13)), child: Icon(task.mode == 'audio' ? Icons.headphones_rounded : Icons.movie_outlined, color: _accent)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(task.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(task.displaySource, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
            ])),
            const SizedBox(width: 10),
            _StatusChip(status: task.status),
          ]),
          if (task.status == DownloadStatus.downloading || task.status == DownloadStatus.processing) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: task.status == DownloadStatus.processing ? null : task.progress, minHeight: 6, borderRadius: BorderRadius.circular(10)),
            const SizedBox(height: 8),
            Row(children: [
              Text(task.status == DownloadStatus.processing ? 'Post-processing' : _progressLabel(task), style: theme.textTheme.labelSmall?.copyWith(color: _muted)),
              const Spacer(),
              if (task.etaSeconds != null && task.status == DownloadStatus.downloading)
                Text('~${_duration(task.etaSeconds!)} left', style: theme.textTheme.labelSmall?.copyWith(color: _muted)),
            ]),
          ],
          if (task.status == DownloadStatus.queued || task.status == DownloadStatus.extracting || task.status == DownloadStatus.submitting || task.status == DownloadStatus.verifying || task.status == DownloadStatus.publishing) ...[
            const SizedBox(height: 12),
            Row(children: [
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 9),
              Text(task.stage ?? _statusLabel(task.status), style: theme.textTheme.labelMedium?.copyWith(color: _muted)),
            ]),
          ],
          if (isFailed && task.error != null) ...[
            const SizedBox(height: 12),
            Text(task.error!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
          ],
          if (task.status == DownloadStatus.completed) ...[
            const SizedBox(height: 12),
            Row(children: [
              const Icon(Icons.verified_outlined, size: 16, color: Color(0xFF238A62)),
              const SizedBox(width: 7),
              Expanded(child: Text('Output verified and published to the selected folder.', style: theme.textTheme.bodySmall?.copyWith(color: _muted))),
            ]),
          ],
          if (active) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: onCancel, icon: const Icon(Icons.close_rounded, size: 17), label: const Text('Cancel'))),
          ],
        ]),
      ),
    );
  }

  static String _progressLabel(DownloadTask task) {
    final percent = task.progress == null ? null : '${(task.progress! * 100).toStringAsFixed(0)}%';
    final amount = task.bytesDownloaded == null ? null : _bytes(task.bytesDownloaded!);
    final total = task.bytesTotal == null ? null : _bytes(task.bytesTotal!);
    final size = amount == null ? null : total == null ? amount : '$amount / $total';
    return [if (percent != null) percent, if (size != null) size, if (task.speedBytesPerSecond != null) '${_bytes(task.speedBytesPerSecond!.round())}/s'].join(' · ').ifEmpty('Downloading');
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final DownloadStatus status;
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      DownloadStatus.completed => ('Verified', const Color(0xFF238A62)),
      DownloadStatus.failed => ('Failed', Theme.of(context).colorScheme.error),
      DownloadStatus.canceled => ('Canceled', _muted),
      DownloadStatus.downloading => ('Downloading', _accent),
      DownloadStatus.processing => ('Processing', _accent),
      DownloadStatus.verifying => ('Verifying', _accent),
      DownloadStatus.publishing => ('Publishing', _accent),
      DownloadStatus.extracting => ('Extracting', _accent),
      DownloadStatus.queued => ('Queued', _muted),
      DownloadStatus.submitting => ('Adding', _muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

String _statusLabel(DownloadStatus status) => switch (status) {
  DownloadStatus.submitting => 'Sending request to worker…',
  DownloadStatus.queued => 'Waiting for an available worker slot',
  DownloadStatus.extracting => 'Reading media information',
  DownloadStatus.downloading => 'Downloading',
  DownloadStatus.processing => 'Post-processing',
  DownloadStatus.verifying => 'Checking the output file',
  DownloadStatus.publishing => 'Publishing to the selected folder',
  DownloadStatus.completed => 'Verified and published',
  DownloadStatus.failed => 'Failed',
  DownloadStatus.canceled => 'Canceled',
};

String _bytes(int value) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var size = value.toDouble();
  var unit = 0;
  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit++;
  }
  return '${size >= 100 || unit == 0 ? size.toStringAsFixed(0) : size.toStringAsFixed(1)} ${units[unit]}';
}

String _duration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '${minutes}m';
  return '${minutes ~/ 60}h ${minutes % 60}m';
}

class _EngineCard extends StatelessWidget {
  const _EngineCard({required this.controller, this.compact = false});
  final DownloadController controller;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = controller.canDownload;
    final workerConnected = controller.isConnected;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(ready ? Icons.check_circle_rounded : Icons.circle_outlined, size: 18, color: ready ? const Color(0xFF238A62) : _muted),
          const SizedBox(width: 8),
          Text(ready ? 'Engine ready' : workerConnected ? 'Downloads unavailable' : 'Private engine offline', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
        ]),
        if (!compact) ...[
          const SizedBox(height: 8),
          Text(controller.connectionMessage ?? 'Connect the desktop engine to enable downloads.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
          const SizedBox(height: 12),
          if (!workerConnected) OutlinedButton.icon(
            onPressed: controller.isConnecting ? null : controller.connect,
            icon: const Icon(Icons.sync_rounded, size: 16),
            label: Text(controller.isConnecting ? 'Connecting…' : 'Connect engine'),
          ),
        ] else ...[
          const SizedBox(height: 5),
          Text('Desktop prototype · Python worker', style: theme.textTheme.labelSmall?.copyWith(color: _muted)),
        ],
      ]),
    );
  }
}

class HistoryPage extends StatelessWidget {
  const HistoryPage({required this.controller, super.key});
  final DownloadController controller;
  @override
  Widget build(BuildContext context) {
    final history = controller.tasks.where((task) => task.status == DownloadStatus.completed || task.status == DownloadStatus.failed || task.status == DownloadStatus.canceled).toList();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(padding: const EdgeInsets.fromLTRB(32, 20, 32, 40), children: [
          Text('Recent activity', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('History is currently held in memory for this session. Persistent local storage is planned next.', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: _muted)),
          const SizedBox(height: 24),
          if (history.isEmpty)
            const _EmptyQueue()
          else
            ...history.map((task) => Padding(padding: const EdgeInsets.only(bottom: 12), child: DownloadTaskCard(task: task, onCancel: () {}))),
        ]),
      ),
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.controller, super.key});
  final DownloadController controller;
  @override
  Widget build(BuildContext context) {
    final capabilities = controller.capabilities ?? const <String, dynamic>{};
    final diagnostics = controller.engineDiagnostics ?? const <String, dynamic>{};
    final entries = <(String, String)>[
      ('Desktop worker', controller.isConnected ? 'Connected over JSON Lines protocol v1' : 'Not connected'),
      ('Python runtime', diagnostics['pythonVersion']?.toString() ?? 'Not reported'),
      ('yt-dlp', diagnostics['ytDlpVersion']?.toString() ?? 'Not installed'),
      ('yt-dlp-ejs', diagnostics['ytDlpEjsVersion']?.toString() ?? 'Not installed'),
      ('Deno', diagnostics['javascriptRuntimeVersion']?.toString() ?? 'Not bundled/configured'),
      ('FFmpeg', diagnostics['ffmpegVersion']?.toString() ?? 'Not bundled/configured'),
      ('FFprobe', diagnostics['ffprobeVersion']?.toString() ?? 'Not bundled/configured'),
      ('Output validation', diagnostics['mediaVerification'] == true
          ? 'Readable file and audio/video stream verified'
          : 'Development mode: regular, readable, non-empty file only'),
      ('Task persistence', 'Session-only; closes clear queue and history'),
      ('Android engine', 'Not supported in this implementation stage'),
      ('Pause / resume', capabilities['pauseMode']?.toString() ?? 'Not available'),
      ('Cookies and proxy', 'Not implemented; no credentials are stored'),
      ('Updates', 'Not implemented'),
    ];
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(padding: const EdgeInsets.fromLTRB(32, 20, 32, 40), children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Prototype status and engine capabilities.', style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: _muted)),
          const SizedBox(height: 22),
          _EngineCard(controller: controller),
          const SizedBox(height: 14),
          Card(child: Column(children: [
            for (var index = 0; index < entries.length; index++) ...[
              ListTile(
                title: Text(entries[index].$1, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(entries[index].$2),
              ),
              if (index != entries.length - 1) const Divider(height: 1, indent: 16, endIndent: 16),
            ],
          ])),
          const SizedBox(height: 16),
          Text('Local-first by default', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('The app does not include telemetry, browser-cookie import, automatic update checks, or cloud sync in this prototype.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: _muted)),
        ]),
      ),
    );
  }
}
