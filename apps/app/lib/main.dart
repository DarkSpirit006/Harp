import 'dart:io';

import 'package:material_ui/material_ui.dart';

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
      _Destination('Home', Icons.home_rounded),
      _Destination('Downloads', Icons.download_rounded),
      _Destination('History', Icons.history_rounded),
      _Destination('Settings', Icons.tune_rounded),
    ];
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final content = switch (selectedIndex) {
          1 => DownloadsPage(controller: widget.controller),
          2 => HistoryPage(controller: widget.controller),
          3 => SettingsPage(controller: widget.controller),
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
      _Destination('Home', Icons.home_rounded),
      _Destination('Downloads', Icons.download_rounded),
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
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: Image.asset(
      'assets/harp_seal_icon.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: 'Harp seal download icon',
    ),
  );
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
        Text(connected ? 'Engine ready' : controller.isConnecting ? 'Connecting' : workerConnected ? 'yt-dlp missing' : 'Engine offline', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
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
            Text('Your media, on your terms.', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.8)),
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
              Text('Recent downloads', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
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
  late final TextEditingController _formatController;
  String _mode = 'video';
  String _audioFormat = 'mp3';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController();
    _outputController = TextEditingController(text: _defaultOutputDirectory());
    _formatController = TextEditingController();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _outputController.dispose();
    _formatController.dispose();
    super.dispose();
  }

  static String _defaultOutputDirectory() {
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.current.path;
    return '$home${Platform.pathSeparator}Downloads';
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    final error = await widget.controller.enqueue(
      url: _urlController.text,
      outputDirectory: _outputController.text,
      mode: _mode,
      formatId: _mode == 'video' ? _formatController.text : null,
      audioFormat: _audioFormat,
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    } else {
      _urlController.clear();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to the local engine queue.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: _accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.add_link_rounded, color: _accent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Add a download', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text('Links stay on your device; nothing is uploaded by this app.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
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
            onSubmitted: (_) => FocusScope.of(context).nextFocus(),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, constraints) {
            final modeControl = SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'video', label: Text('Video'), icon: Icon(Icons.smart_display_outlined)),
                ButtonSegment(value: 'audio', label: Text('Audio'), icon: Icon(Icons.headphones_rounded)),
              ],
              selected: <String>{_mode},
              onSelectionChanged: (selection) => setState(() => _mode = selection.first),
              showSelectedIcon: false,
            );
            final options = _mode == 'audio'
                ? DropdownButtonFormField<String>(
                    initialValue: _audioFormat,
                    decoration: const InputDecoration(labelText: 'Audio format', prefixIcon: Icon(Icons.graphic_eq_rounded)),
                    items: const [
                      DropdownMenuItem(value: 'mp3', child: Text('MP3')),
                      DropdownMenuItem(value: 'm4a', child: Text('M4A')),
                      DropdownMenuItem(value: 'opus', child: Text('OPUS')),
                      DropdownMenuItem(value: 'flac', child: Text('FLAC')),
                      DropdownMenuItem(value: 'wav', child: Text('WAV')),
                    ],
                    onChanged: (value) => setState(() => _audioFormat = value ?? 'mp3'),
                  )
                : TextField(
                    controller: _formatController,
                    decoration: const InputDecoration(labelText: 'Format ID (optional)', hintText: 'e.g. 137+140', prefixIcon: Icon(Icons.tune_rounded)),
                  );
            if (constraints.maxWidth > 680) {
              return Row(children: [Expanded(child: modeControl), const SizedBox(width: 14), Expanded(child: options)]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [modeControl, const SizedBox(height: 12), options]);
          }),
          const SizedBox(height: 14),
          TextField(
            controller: _outputController,
            decoration: const InputDecoration(labelText: 'Save to folder', prefixIcon: Icon(Icons.folder_outlined)),
          ),
          const SizedBox(height: 17),
          Row(children: [
            const Icon(Icons.info_outline_rounded, size: 16, color: _muted),
            const SizedBox(width: 7),
            Expanded(child: Text('Requires a connected desktop worker and a supported source.', style: theme.textTheme.bodySmall?.copyWith(color: _muted))),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _submitting || !widget.controller.canDownload ? null : _submit,
              icon: _submitting ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.arrow_downward_rounded, size: 18),
              label: Text(_submitting ? 'Adding…' : 'Add to queue'),
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15)),
            ),
          ]),
        ]),
      ),
    );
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
          Text(connected ? 'Desktop engine connected' : workerConnected ? 'Worker connected; engine dependency missing' : 'Desktop engine is not connected', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(controller.connectionMessage ?? 'The first run needs Python 3.11+ and the worker available in this project.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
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
    final active = <DownloadStatus>{DownloadStatus.submitting, DownloadStatus.queued, DownloadStatus.extracting, DownloadStatus.downloading, DownloadStatus.processing}.contains(task.status);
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
              Text(task.url, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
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
          if (task.status == DownloadStatus.queued || task.status == DownloadStatus.extracting || task.status == DownloadStatus.submitting) ...[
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
              Expanded(child: Text('Engine finished. Verify the file in the destination before treating it as complete.', style: theme.textTheme.bodySmall?.copyWith(color: _muted))),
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
      DownloadStatus.completed => ('Engine done', const Color(0xFF238A62)),
      DownloadStatus.failed => ('Failed', Theme.of(context).colorScheme.error),
      DownloadStatus.canceled => ('Canceled', _muted),
      DownloadStatus.downloading => ('Downloading', _accent),
      DownloadStatus.processing => ('Processing', _accent),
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
  DownloadStatus.completed => 'Engine finished',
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
          Text(ready ? 'Engine ready' : workerConnected ? 'yt-dlp missing' : 'Worker offline', style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
        ]),
        if (!compact) ...[
          const SizedBox(height: 8),
          Text(controller.connectionMessage ?? 'Connect the desktop engine to enable downloads.', style: theme.textTheme.bodySmall?.copyWith(color: _muted)),
          const SizedBox(height: 12),
          if (!ready) OutlinedButton.icon(onPressed: controller.isConnecting ? null : controller.connect, icon: const Icon(Icons.sync_rounded, size: 16), label: Text(controller.isConnecting ? 'Connecting…' : 'Connect worker')),
        ] else ...[
          const SizedBox(height: 5),
          Text('Desktop prototype · Python worker', style: theme.textTheme.labelSmall?.copyWith(color: _muted)),
        ],
      ]),
    );
  }
}

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({required this.controller, super.key});

  final DownloadController controller;

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesFilter(DownloadTask task) {
    switch (_filter) {
      case 'Active':
        return task.status == DownloadStatus.submitting ||
            task.status == DownloadStatus.queued ||
            task.status == DownloadStatus.extracting ||
            task.status == DownloadStatus.downloading ||
            task.status == DownloadStatus.processing;
      case 'Completed':
        return task.status == DownloadStatus.completed;
      case 'Failed':
        return task.status == DownloadStatus.failed;
      case 'Canceled':
        return task.status == DownloadStatus.canceled;
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _searchController.text.trim().toLowerCase();
    final tasks = widget.controller.tasks.where((task) {
      final matchesQuery = query.isEmpty ||
          task.displayTitle.toLowerCase().contains(query) ||
          task.url.toLowerCase().contains(query);
      return matchesQuery && _matchesFilter(task);
    }).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
          children: [
            Text(
              'All downloads',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Search and manage your current download tasks.',
              style: theme.textTheme.bodyLarge?.copyWith(color: _muted),
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search downloads…',
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final value in ['All', 'Active', 'Completed', 'Failed', 'Canceled'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(value),
                        selected: _filter == value,
                        onSelected: (_) => setState(() => _filter = value),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (tasks.isEmpty)
              const _EmptyQueue()
            else
              ...tasks.map((task) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DownloadTaskCard(
                      task: task,
                      onCancel: () => widget.controller.cancel(task.id),
                    ),
                  )),
          ],
        ),
      ),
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
    final entries = <(String, String)>[
      ('Desktop worker', controller.isConnected ? 'Connected over JSON Lines protocol v1' : 'Not connected'),
      ('Task persistence', 'Session-only in this initial scaffold'),
      ('Android engine', 'Native Kotlin adapter not implemented'),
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
                trailing: const Icon(Icons.chevron_right_rounded),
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
