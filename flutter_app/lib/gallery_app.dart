import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'gallery_controller.dart';
import 'window_bridge.dart';

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSize = 12;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 96 * 1024 * 1024;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Python image engine',
    ], await rootBundle.loadString('assets/PYTHON_NOTICES'));
  });
  final folders = <String>[];
  String? report;
  var diagnostic = false;
  for (var index = 0; index < arguments.length; index++) {
    if (arguments[index] == '--smoke-test-gui') {
      diagnostic = true;
    } else if (arguments[index] == '--test-report' &&
        index + 1 < arguments.length) {
      report = arguments[++index];
    } else {
      folders.add(arguments[index]);
    }
  }
  if (report != null && !diagnostic) exit(2);
  if (diagnostic && report == null) exit(2);
  runApp(
    GalleryApplication(
      controller: GalleryController(PythonBackend()),
      initialFolders: folders,
      diagnosticReport: diagnostic ? report : null,
    ),
  );
}

class GalleryApplication extends StatelessWidget {
  const GalleryApplication({
    super.key,
    required this.controller,
    this.bridge = const WindowBridge(),
    this.desktopIntegration = true,
    this.initialFolders = const [],
    this.diagnosticReport,
  });
  final GalleryController controller;
  final WindowBridge bridge;
  final bool desktopIntegration;
  final List<String> initialFolders;
  final String? diagnosticReport;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Extended Gallery',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xff090e18),
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff6494ff),
        brightness: Brightness.dark,
        surface: const Color(0xff131c2c),
      ),
      fontFamily: 'Segoe UI',
      fontFamilyFallback: const ['Malgun Gothic'],
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 450),
      ),
    ),
    home: GalleryHome(
      controller: controller,
      bridge: bridge,
      desktopIntegration: desktopIntegration,
      initialFolders: initialFolders,
      diagnosticReport: diagnosticReport,
    ),
  );
}

class GalleryHome extends StatefulWidget {
  const GalleryHome({
    super.key,
    required this.controller,
    required this.bridge,
    required this.desktopIntegration,
    required this.initialFolders,
    this.diagnosticReport,
  });
  final GalleryController controller;
  final WindowBridge bridge;
  final bool desktopIntegration;
  final List<String> initialFolders;
  final String? diagnosticReport;
  @override
  State<GalleryHome> createState() => _GalleryHomeState();
}

class _GalleryHomeState extends State<GalleryHome> {
  GalleryController get c => widget.controller;
  final _intervalFocus = FocusNode();
  final _intervalText = TextEditingController(text: '3');
  final _keyboardFocus = FocusNode();
  Timer? _hideTimer;
  bool _fullscreen = false;
  bool _controlsVisible = true;
  bool _closing = false;
  bool _switchingFullscreen = false;
  String t(String ko, String en) => c.language == 'en' ? en : ko;
  @override
  void initState() {
    super.initState();
    if (widget.desktopIntegration) widget.bridge.onClose(_close);
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    await c.connect();
    if (widget.initialFolders.isNotEmpty) {
      await c.loadFolders(widget.initialFolders.take(5).toList());
    }
    if (widget.diagnosticReport != null) await _runDiagnostic();
  }

  Future<void> _runDiagnostic() async {
    final result = <String, Object?>{
      'check': 'flutter-python-gui',
      'status': 'ok',
    };
    var code = 0;
    try {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (c.ready && c.image == null && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (!c.ready || c.image == null) {
        throw StateError('Bundled Python image rendering failed');
      }
      await WidgetsBinding.instance.endOfFrame;
      final path = c.current!.path;
      c.setInterval(3600);
      c.toggleShuffle();
      c.togglePlayback();
      await c.setLanguage('en');
      await WidgetsBinding.instance.endOfFrame;
      if (!c.playing || c.current?.path != path) {
        throw StateError('Language switch changed playback');
      }
      await c.setLanguage('ko');
      await _setFullscreen(true);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await _setFullscreen(false);
      c.pause();
      result.addAll({
        'backend': 'bundled-python',
        'files': c.files.length,
        'image_bytes': c.image!.length,
        'language_switch': true,
        'fullscreen': true,
      });
    } catch (error) {
      code = 1;
      result.addAll({'status': 'error', 'error': '$error'});
    }
    await File(widget.diagnosticReport!).writeAsString(jsonEncode(result));
    await c.close();
    exit(code);
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    _hideTimer?.cancel();
    await c.close();
    if (widget.desktopIntegration) await widget.bridge.destroy();
  }

  Future<void> _openFolders() async {
    if (!c.ready || c.scanning) return;
    c.pause();
    try {
      final selected = <String>[];
      while (selected.length < 5 && mounted) {
        final batch = await widget.bridge.chooseFolders(
          t(
            '사진 폴더 선택 (${selected.length}/5)',
            'Select photo folders (${selected.length}/5)',
          ),
        );
        if (!mounted || batch.isEmpty) break;
        final unique = [...selected];
        for (final folder in batch) {
          if (!unique.any(
            (item) => item.toLowerCase() == folder.toLowerCase(),
          )) {
            unique.add(folder);
          }
        }
        if (unique.length > 5) {
          _notice(
            t('폴더는 최대 5개까지 선택할 수 있습니다.', 'Select no more than five folders.'),
          );
          continue;
        }
        selected
          ..clear()
          ..addAll(unique);
        if (selected.length == 5 || !mounted) break;
        final more = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(t('다른 폴더도 추가할까요?', 'Add another folder?')),
            content: Text(
              t(
                '폴더 ${selected.length}개를 선택했습니다. 다른 위치의 폴더도 추가할 수 있습니다.',
                '${selected.length} folder(s) selected. You can add folders from another location.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(t('취소', 'Cancel')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(t('폴더 추가', 'Add folder')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(t('이 폴더로 열기', 'Open selection')),
              ),
            ],
          ),
        );
        if (more == null) return;
        if (!more) break;
      }
      if (!mounted || selected.isEmpty) return;
      if (selected.length > 5) {
        _notice(
          t('폴더는 최대 5개까지 선택할 수 있습니다.', 'Select no more than five folders.'),
        );
        return;
      }
      await c.loadFolders(selected);
      if (mounted && c.folderWarnings > 0) {
        _notice(
          t(
            '일부 폴더를 읽지 못해 건너뛰었습니다.',
            'Some folders could not be read and were skipped.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        _notice(t('폴더 선택창을 열지 못했습니다.', 'Could not open the folder picker.'));
      }
    }
    if (mounted) _keyboardFocus.requestFocus();
  }

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  Future<void> _setFullscreen(bool value) async {
    if (_switchingFullscreen || value == _fullscreen || !mounted) return;
    _switchingFullscreen = true;
    try {
      if (widget.desktopIntegration) await widget.bridge.setFullscreen(value);
      if (mounted) {
        setState(() {
          _fullscreen = value;
          _controlsVisible = true;
        });
      }
      _showControls();
    } catch (_) {
      if (mounted) {
        _notice(t('전체화면으로 전환하지 못했습니다.', 'Could not change fullscreen mode.'));
      }
    } finally {
      _switchingFullscreen = false;
    }
  }

  void _showControls() {
    if (!_fullscreen) return;
    if (!_controlsVisible && mounted) setState(() => _controlsVisible = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _fullscreen && !_intervalFocus.hasFocus) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  Future<void> _play() async {
    if (!c.canNavigate) {
      if (c.files.isEmpty) await _openFolders();
      if (!c.canNavigate) return;
    }
    final starting = !c.playing;
    c.togglePlayback();
    if (starting) await _setFullscreen(true);
  }

  void _commitInterval() {
    c.setInterval(double.tryParse(_intervalText.text.trim()) ?? 3);
    _intervalText.text = _formatInterval();
    _keyboardFocus.requestFocus();
  }

  String _formatInterval() => c.interval == c.interval.roundToDouble()
      ? c.interval.toInt().toString()
      : c.interval.toStringAsFixed(1);
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_intervalFocus.hasFocus &&
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      c.step(1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      c.step(-1);
    } else if (key == LogicalKeyboardKey.space) {
      unawaited(_play());
    } else if (key == LogicalKeyboardKey.keyO) {
      unawaited(_openFolders());
    } else if (key == LogicalKeyboardKey.keyR) {
      c.toggleShuffle();
    } else if (key == LogicalKeyboardKey.keyS) {
      c.pause();
    } else if (key == LogicalKeyboardKey.keyF) {
      unawaited(_setFullscreen(!_fullscreen));
    } else if (key == LogicalKeyboardKey.escape) {
      unawaited(_setFullscreen(false));
    } else if (key == LogicalKeyboardKey.keyQ) {
      unawaited(_close());
    } else if (key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.equal) {
      c.setInterval(c.interval + 1);
      _intervalText.text = _formatInterval();
    } else if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      c.setInterval(c.interval - 1);
      _intervalText.text = _formatInterval();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _license() async {
    final text = await rootBundle.loadString('assets/PROJECT_LICENSE');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('라이선스', 'License')),
        content: SizedBox(
          width: 650,
          height: 350,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              showLicensePage(
                context: context,
                applicationName: 'Extended Gallery',
                applicationVersion: '2.0.0',
                applicationLegalese: 'Copyright © 2026 noobcoderbkr.',
              );
            },
            child: Text(t('오픈소스 고지', 'Third-party notices')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('닫기', 'Close')),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _intervalFocus.dispose();
    _intervalText.dispose();
    _keyboardFocus.dispose();
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    focusNode: _keyboardFocus,
    onKeyEvent: _key,
    child: MouseRegion(
      onHover: (_) => _showControls(),
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                if (_controlsVisible) _header(),
                Expanded(child: _viewer()),
                if (_controlsVisible) _footer(),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _header() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
    decoration: const BoxDecoration(
      color: Color(0xff101827),
      border: Border(bottom: BorderSide(color: Color(0xff253147))),
    ),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: const Color(0xff2c5fd9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.landscape_outlined,
            size: 25,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Extended Gallery',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              Text(
                t('사진을 한곳에, 감상은 편하게', 'Your photos, beautifully together'),
                style: const TextStyle(fontSize: 11, color: Color(0xff9aaecb)),
              ),
            ],
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 820)
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 7,
                  color: c.ready
                      ? const Color(0xff7bdcb2)
                      : const Color(0xffffb96a),
                ),
                const SizedBox(width: 7),
                Text(
                  c.ready
                      ? t('이미지 엔진 준비됨', 'Image engine ready')
                      : t('이미지 엔진 연결 중', 'Connecting image engine'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xffb8c8df),
                  ),
                ),
              ],
            ),
          ),
        PopupMenuButton<String>(
          tooltip: 'Language',
          icon: const Icon(Icons.translate, size: 21),
          onSelected: (value) => unawaited(c.setLanguage(value)),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'ko', child: Text('한국어')),
            const PopupMenuItem(value: 'en', child: Text('English')),
          ],
        ),
        IconButton(
          tooltip: t('라이선스', 'License'),
          onPressed: _license,
          icon: const Icon(Icons.info_outline, size: 21),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: c.ready && !c.scanning ? _openFolders : null,
          icon: const Icon(Icons.create_new_folder_outlined, size: 18),
          label: Text(t('폴더 열기', 'Open folders')),
        ),
      ],
    ),
  );

  Widget _viewer() => LayoutBuilder(
    builder: (context, constraints) {
      final ratio = MediaQuery.devicePixelRatioOf(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          c.setViewport(
            (constraints.maxWidth * ratio).round(),
            (constraints.maxHeight * ratio).round(),
          );
        }
      });
      return Container(
        color: const Color(0xff090e18),
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (c.image != null)
              Padding(
                padding: EdgeInsets.all(_fullscreen ? 0 : 16),
                child: Image.memory(
                  c.image!,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => Center(
                    child: Text(
                      t('사진을 표시하지 못했습니다.', 'Could not display this photo.'),
                    ),
                  ),
                ),
              ),
            if (c.image == null) _empty(),
            if (c.busy || c.scanning)
              Positioned(
                top: 18,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xee172338),
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        t('불러오는 중', 'Loading'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            if (c.problem != null && c.image != null)
              Positioned(
                top: 12,
                left: 20,
                child: c.problem == 'engine'
                    ? ActionChip(
                        onPressed: c.connect,
                        avatar: const Icon(Icons.refresh),
                        label: Text(_problemText()),
                      )
                    : Chip(label: Text(_problemText())),
              ),
          ],
        ),
      );
    },
  );
  String _problemText() => switch (c.problem) {
    'engine' => t(
      '이미지 엔진이 멈췄습니다. 다시 연결해 주세요.',
      'The image engine stopped. Reconnect to continue.',
    ),
    'folders' => t(
      '폴더를 읽지 못해 기존 사진 목록을 유지했습니다.',
      'Could not read the folders. Your previous list was kept.',
    ),
    'settings' => t(
      '언어 설정을 저장하지 못했습니다.',
      'Could not save the language preference.',
    ),
    'empty' => t('지원되는 사진이 없습니다.', 'No supported photos found.'),
    'unreadable' => t(
      '읽을 수 있는 사진이 없습니다.',
      'None of these photos could be read.',
    ),
    _ => '',
  };
  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(30),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: const Color(0xff142342),
                borderRadius: BorderRadius.circular(26),
              ),
              child: Icon(
                c.problem == 'engine'
                    ? Icons.power_off_outlined
                    : Icons.photo_library_outlined,
                size: 42,
                color: const Color(0xff81a6ff),
              ),
            ),
            const SizedBox(height: 25),
            Text(
              c.problem != null
                  ? _problemText()
                  : t('사진을 모아, 편하게 감상하세요', 'Make room for your photos'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Text(
              t(
                '최대 5개 폴더의 사진을 하나의 슬라이드쇼로 즐기세요.\nJPG · PNG · TIFF · GIF · WEBP · BMP',
                'Bring up to five folders into one slideshow.\nJPG · PNG · TIFF · GIF · WEBP · BMP',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                height: 1.8,
                fontSize: 13,
                color: Color(0xff9aaecb),
              ),
            ),
            const SizedBox(height: 26),
            if (c.connecting)
              const CircularProgressIndicator()
            else if (!c.ready)
              FilledButton.icon(
                onPressed: c.connect,
                icon: const Icon(Icons.refresh),
                label: Text(t('다시 연결', 'Reconnect')),
              )
            else
              FilledButton.icon(
                onPressed: _openFolders,
                icon: const Icon(Icons.folder_open),
                label: Text(t('사진 폴더 선택', 'Choose photo folders')),
              ),
            const SizedBox(height: 20),
            Text(
              t(
                'O  폴더 열기     Space  재생 / 일시정지     F  전체화면',
                'O  Open folders     Space  Play / pause     F  Fullscreen',
              ),
              style: const TextStyle(fontSize: 11, color: Color(0xff788ba8)),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _footer() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
    decoration: const BoxDecoration(
      color: Color(0xff101827),
      border: Border(top: BorderSide(color: Color(0xff253147))),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                c.current?.name ?? t('선택한 사진이 없습니다', 'No photo selected'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Color(0xffb8c8df)),
              ),
            ),
            Text(
              c.files.isEmpty
                  ? '0 / 0'
                  : '${c.position + 1} / ${c.files.length}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 16),
            Text(
              t('폴더 ${c.folders.length}개', '${c.folders.length} folders'),
              style: const TextStyle(fontSize: 11, color: Color(0xff91a5c4)),
            ),
            if (c.failed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  t('건너뜀 ${c.failed.length}', 'Skipped ${c.failed.length}'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xffffbd78),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            IconButton(
              tooltip: t('이전 (←)', 'Previous (←)'),
              onPressed: c.canNavigate ? () => c.step(-1) : null,
              icon: const Icon(Icons.skip_previous_rounded),
            ),
            FilledButton.icon(
              onPressed: c.ready ? _play : null,
              icon: Icon(
                c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(
                c.playing ? t('일시정지', 'Pause') : t('슬라이드쇼', 'Slideshow'),
              ),
            ),
            IconButton(
              tooltip: t('다음 (→)', 'Next (→)'),
              onPressed: c.canNavigate ? () => c.step(1) : null,
              icon: const Icon(Icons.skip_next_rounded),
            ),
            IconButton(
              tooltip: t('정지 (S)', 'Stop (S)'),
              onPressed: c.playing ? c.pause : null,
              icon: const Icon(Icons.stop_rounded),
            ),
            FilterChip(
              selected: c.shuffled,
              avatar: const Icon(Icons.shuffle, size: 16),
              label: Text(t('랜덤', 'Shuffle')),
              onSelected: (_) => c.toggleShuffle(),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 86,
              child: TextField(
                focusNode: _intervalFocus,
                controller: _intervalText,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onSubmitted: (_) => _commitInterval(),
                onTapOutside: (_) => _commitInterval(),
                decoration: InputDecoration(
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixText: t('초', 'sec'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: t('전체화면 (F / Esc)', 'Fullscreen (F / Esc)'),
              onPressed: () => _setFullscreen(!_fullscreen),
              icon: Icon(
                _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
