import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';
import 'gallery_controller.dart';
import 'folder_selection_dialog.dart';
import 'gallery_design.dart';
import 'native_motion.dart';
import 'sr1_controller.dart';
import 'sr1_panel.dart';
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
    theme: GalleryStyle.theme(),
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
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final Sr1Controller _sr1;
  final _intervalFocus = FocusNode();
  final _intervalText = TextEditingController(text: '3');
  final _keyboardFocus = FocusNode();
  Timer? _hideTimer;
  bool _fullscreen = false;
  bool _controlsVisible = true;
  bool _closing = false;
  bool _switchingFullscreen = false;
  bool _choosingFolders = false;
  bool _startupVisible = true;
  final _startupFinished = Completer<void>();
  String t(String ko, String en) => c.language == 'en' ? en : ko;
  @override
  void initState() {
    super.initState();
    _sr1 = Sr1Controller(c);
    if (widget.desktopIntegration) widget.bridge.onClose(_close);
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    await c.connect();
    if (!mounted) return;
    if (widget.initialFolders.isNotEmpty) {
      await c.loadFolders(widget.initialFolders);
    }
    if (widget.diagnosticReport != null) {
      await _startupFinished.future;
      if (mounted) await _runDiagnostic();
    }
  }

  void _finishStartup() {
    if (_startupVisible && mounted) setState(() => _startupVisible = false);
    if (!_startupFinished.isCompleted) _startupFinished.complete();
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
      if (!await widget.bridge.windowIconReady()) {
        throw StateError('The native window icon is not the project logo');
      }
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
      _scaffoldKey.currentState!.openEndDrawer();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final scaffold = _scaffoldKey.currentState!;
      if (!scaffold.isEndDrawerOpen || _sr1.enabled || _sr1.connected) {
        throw StateError('SR1 panel did not open in its safe default state');
      }
      scaffold.closeEndDrawer();
      await _setFullscreen(false);
      c.pause();
      result.addAll({
        'backend': 'bundled-python',
        'files': c.files.length,
        'image_bytes': c.image!.length,
        'language_switch': true,
        'fullscreen': true,
        'window_icon': true,
        'startup_animation': true,
        'sr1_panel': true,
        'motion_engine': NativeMotion.instance == null ? 'dart' : 'rust',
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
    await _sr1.stop();
    await c.close();
    if (widget.desktopIntegration) await widget.bridge.destroy();
  }

  Future<void> _openFolders() async {
    if (!c.ready || c.scanning || _choosingFolders) return;
    _choosingFolders = true;
    final wasPlaying = c.playing;
    var opened = false;
    c.pause();
    try {
      var selected = uniqueFolderPaths(c.folders);
      var latest = <String>[];
      var pickMore = true;
      while (mounted && !_closing) {
        if (pickMore) {
          final batch = await widget.bridge.chooseFolders(
            t('사진 폴더 지정', 'Select photo folders'),
          );
          if (!mounted || _closing) return;
          if (batch.isEmpty) {
            if (latest.isEmpty) return;
          } else {
            final uniqueBatch = uniqueFolderPaths(batch);
            latest = uniqueBatch;
            selected = uniqueFolderPaths([...selected, ...latest]);
          }
        }
        if (!mounted) return;
        final choice = await showDialog<FolderSelectionResult>(
          context: context,
          builder: (_) => FolderSelectionDialog(
            folders: selected,
            latestFolders: latest,
            english: c.language == 'en',
          ),
        );
        if (!mounted || choice == null) return;
        selected = List.of(choice.folders);
        if (choice.choice == FolderChoice.add) {
          pickMore = true;
          continue;
        }
        final chosen = selected;
        if (chosen.isEmpty) {
          pickMore = false;
          continue;
        }
        opened = true;
        await c.loadFolders(chosen);
        if (mounted && c.folderWarnings > 0) {
          _notice(
            t(
              '일부 폴더를 읽지 못해 건너뛰었습니다.',
              'Some folders could not be read and were skipped.',
            ),
          );
        }
        return;
      }
    } catch (_) {
      if (mounted) {
        _notice(t('폴더 선택창을 열지 못했습니다.', 'Could not open the folder picker.'));
      }
    } finally {
      _choosingFolders = false;
      if (mounted && !_closing) {
        if (!opened && wasPlaying && c.ready && !c.playing) c.togglePlayback();
        _keyboardFocus.requestFocus();
      }
    }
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

  void _stepInterval(int delta) {
    c.setInterval(
      (double.tryParse(_intervalText.text.trim()) ?? c.interval) + delta,
    );
    _intervalText.text = _formatInterval();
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
    if (_startupVisible) _finishStartup();
    if (_fullscreen &&
        !_controlsVisible &&
        event.logicalKey == LogicalKeyboardKey.tab) {
      _showControls();
      return KeyEventResult.handled;
    }
    if (_intervalFocus.hasFocus &&
        event.logicalKey != LogicalKeyboardKey.escape) {
      if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
          event.logicalKey == LogicalKeyboardKey.arrowDown) {
        _stepInterval(event.logicalKey == LogicalKeyboardKey.arrowUp ? 1 : -1);
        return KeyEventResult.handled;
      }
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
                applicationVersion: '0.2.0',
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
    if (!_startupFinished.isCompleted) _startupFinished.complete();
    _hideTimer?.cancel();
    _intervalFocus.dispose();
    _intervalText.dispose();
    _keyboardFocus.dispose();
    _sr1.dispose();
    c.dispose();
    super.dispose();
  }

  Color get _chrome =>
      _fullscreen ? const Color(0xf21e1e20) : GalleryStyle.chrome;
  Color get _rule => _fullscreen ? const Color(0xff39393c) : GalleryStyle.line;
  Color get _muted =>
      _fullscreen ? const Color(0xffb0b0b5) : GalleryStyle.secondary;

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    focusNode: _keyboardFocus,
    onKeyEvent: _key,
    child: MouseRegion(
      onHover: (_) => _showControls(),
      child: ListenableBuilder(
        listenable: c,
        builder: (context, _) => Theme(
          data: GalleryStyle.theme(dark: _fullscreen),
          child: Scaffold(
            key: _scaffoldKey,
            endDrawer: Sr1Panel(controller: _sr1),
            body: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AnimatedOpacity(
                    opacity: _startupVisible ? 0 : 1,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 160),
                    child: _fullscreen
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              _viewer(),
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: _overlay(_header(), 'fullscreen-header'),
                              ),
                              if (c.files.isNotEmpty)
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: _overlay(
                                    _footer(),
                                    'fullscreen-footer',
                                  ),
                                ),
                            ],
                          )
                        : Column(
                            children: [
                              _header(),
                              Expanded(child: _viewer()),
                              if (c.files.isNotEmpty)
                                _footer()
                              else
                                _emptyFooter(),
                            ],
                          ),
                  ),
                  if (_startupVisible)
                    Positioned.fill(
                      child: GalleryStartup(onComplete: _finishStartup),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _overlay(Widget child, String name) => IgnorePointer(
    ignoring: !_controlsVisible,
    child: AnimatedOpacity(
      key: ValueKey(name),
      opacity: _controlsVisible ? 1 : 0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      child: ExcludeFocus(excluding: !_controlsVisible, child: child),
    ),
  );

  Widget _header() => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 24),
    decoration: BoxDecoration(
      color: _chrome,
      border: Border(bottom: BorderSide(color: _rule, width: .7)),
    ),
    child: Row(
      children: [
        const ExcludeSemantics(child: GalleryMark(size: 28)),
        const SizedBox(width: 10),
        const Text(
          'Extended Gallery',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -.2,
          ),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: c.ready && !c.scanning ? _openFolders : null,
          icon: const Icon(Icons.folder_open_outlined, size: 19),
          label: Text(t('폴더 열기', 'Open folders')),
        ),
        const SizedBox(width: 8),
        SizedBox(height: 18, child: VerticalDivider(width: 1, color: _rule)),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: t('더 보기', 'More'),
          icon: const Icon(Icons.more_horiz, size: 22),
          onSelected: (value) {
            if (value == 'sr1') {
              _scaffoldKey.currentState?.openEndDrawer();
            } else if (value == 'license') {
              unawaited(_license());
            } else {
              unawaited(c.setLanguage(value));
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'sr1',
              child: Row(
                children: [
                  const Icon(Icons.tune_rounded, size: 19),
                  const SizedBox(width: 10),
                  Text(t('SR1 자동 제어', 'SR1 automatic control')),
                ],
              ),
            ),
            const PopupMenuDivider(),
            CheckedPopupMenuItem(
              value: 'ko',
              checked: c.language == 'ko',
              child: const Text('한국어'),
            ),
            CheckedPopupMenuItem(
              value: 'en',
              checked: c.language == 'en',
              child: const Text('English'),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: 'license',
              child: Text(t('앱 정보 및 라이선스', 'About & licenses')),
            ),
          ],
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
      return ColoredBox(
        color: c.image != null || _fullscreen
            ? GalleryStyle.canvas
            : GalleryStyle.paper,
        child: SizedBox.expand(
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (c.image != null)
                Padding(
                  padding: EdgeInsets.all(_fullscreen ? 0 : 24),
                  child: Image.memory(
                    c.image!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => Center(
                      child: Text(
                        t(
                          '사진을 표시할 수 없습니다.',
                          'This photo could not be displayed.',
                        ),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              if (c.image == null) _empty(),
              if (c.busy || c.scanning)
                Positioned(
                  top: 18,
                  right: 20,
                  child: Semantics(
                    label: 'Loading',
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: Color(0xff8d8d93),
                      ),
                    ),
                  ),
                ),
              if (c.problem != null && c.image != null)
                Positioned(
                  top: _fullscreen ? 76 : 16,
                  left: 20,
                  right: 20,
                  child: Center(
                    child: Material(
                      color: _chrome,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _problemText(),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (c.problem == 'engine') ...[
                              const SizedBox(width: 12),
                              TextButton(
                                onPressed: c.connect,
                                child: Text(t('다시 연결', 'Reconnect')),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  String _problemText() => switch (c.problem) {
    'engine' => t('사진 처리 엔진에 연결할 수 없습니다.', 'The photo engine is unavailable.'),
    'folders' => t(
      '폴더를 읽을 수 없어 이전 목록을 유지했습니다.',
      'The folders could not be read. Your previous list was kept.',
    ),
    'settings' => t(
      '언어 설정을 저장할 수 없습니다.',
      'The language preference could not be saved.',
    ),
    'empty' => t('이 폴더에는 사진이 없습니다', 'No photos in these folders'),
    'unreadable' => t('사진을 열 수 없습니다', 'These photos could not be opened'),
    _ => '',
  };

  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (c.problem == null)
              GalleryMark(
                size: 76,
                tile: false,
                color: _fullscreen ? GalleryStyle.paper : GalleryStyle.ink,
                background: _fullscreen
                    ? GalleryStyle.canvas
                    : GalleryStyle.paper,
              )
            else
              Icon(
                c.problem == 'engine'
                    ? Icons.link_off_rounded
                    : Icons.photo_outlined,
                size: 40,
                color: GalleryStyle.secondary,
              ),
            const SizedBox(height: 22),
            Text(
              c.problem != null
                  ? _problemText()
                  : t('사진을 열어보세요', 'Open your photos'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                letterSpacing: -.8,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              c.problem == 'engine'
                  ? t(
                      '앱을 다시 연결하거나 배포 폴더를 확인해 주세요.',
                      'Reconnect, or check that the app folder is complete.',
                    )
                  : t(
                      '여러 폴더의 사진을 하나의 슬라이드쇼로.',
                      'All your folders. One slideshow.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, height: 1.6, color: _muted),
            ),
            const SizedBox(height: 26),
            if (c.connecting)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              )
            else if (!c.ready)
              FilledButton(
                onPressed: c.connect,
                child: Text(t('다시 연결', 'Reconnect')),
              )
            else
              FilledButton(
                onPressed: _openFolders,
                child: Text(t('사진 폴더 선택', 'Choose photo folders')),
              ),
            if (c.problem == null) ...[
              const SizedBox(height: 16),
              Text(
                'JPG, PNG, TIFF, GIF, WEBP, BMP',
                style: TextStyle(
                  fontSize: 11,
                  color: _muted,
                  letterSpacing: .2,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _emptyFooter() => Padding(
    padding: const EdgeInsets.only(bottom: 22, top: 10),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _shortcut('O', t('폴더 열기', 'Open folders')),
        const SizedBox(width: 24),
        _shortcut('Space', t('재생 / 일시정지', 'Play / pause')),
        const SizedBox(width: 24),
        _shortcut('F', t('전체화면', 'Fullscreen')),
      ],
    ),
  );

  Widget _shortcut(String key, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: GalleryStyle.line),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          key,
          style: const TextStyle(fontSize: 10, color: GalleryStyle.secondary),
        ),
      ),
      const SizedBox(width: 7),
      Text(
        label,
        style: const TextStyle(fontSize: 11, color: GalleryStyle.secondary),
      ),
    ],
  );

  Widget _intervalArrow(int delta, IconData icon) => SizedBox(
    height: 18,
    width: 26,
    child: IconButton(
      tooltip: delta > 0
          ? t('1초 늘리기', 'Increase by 1 second')
          : t('1초 줄이기', 'Decrease by 1 second'),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      onPressed: () => _stepInterval(delta),
      icon: Icon(icon, size: 18),
    ),
  );

  Widget _footer() => Container(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
    decoration: BoxDecoration(
      color: _chrome,
      border: Border(top: BorderSide(color: _rule, width: .7)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                c.current?.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 20),
            Text(
              '${c.position + 1} / ${c.files.length}',
              style: TextStyle(
                fontSize: 12,
                color: _muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (c.failed.isNotEmpty) ...[
              const SizedBox(width: 12),
              Text(
                t('${c.failed.length}개 건너뜀', '${c.failed.length} skipped'),
                style: TextStyle(fontSize: 11, color: _muted),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            minHeight: 3,
            value: (c.position + 1) / c.files.length,
            color: _muted,
            backgroundColor: _rule,
            semanticsLabel: t('갤러리 진행', 'Gallery progress'),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Expanded(
              child: Text(
                t('폴더 ${c.folders.length}개', '${c.folders.length} folders'),
                style: TextStyle(fontSize: 11, color: _muted),
              ),
            ),
            IconButton(
              tooltip: t('이전 (←)', 'Previous (←)'),
              onPressed: c.canNavigate ? () => c.step(-1) : null,
              icon: const Icon(Icons.skip_previous_rounded, size: 22),
            ),
            const SizedBox(width: 8),
            SizedBox.square(
              dimension: 40,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: _fullscreen
                      ? GalleryStyle.paper
                      : GalleryStyle.ink,
                  foregroundColor: _fullscreen
                      ? GalleryStyle.ink
                      : GalleryStyle.paper,
                ),
                tooltip: c.playing
                    ? t('일시정지 (Space)', 'Pause (Space)')
                    : t('슬라이드쇼 (Space)', 'Slideshow (Space)'),
                onPressed: c.ready ? _play : null,
                icon: Icon(
                  c.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: t('다음 (→)', 'Next (→)'),
              onPressed: c.canNavigate ? () => c.step(1) : null,
              icon: const Icon(Icons.skip_next_rounded, size: 22),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: t('무작위 순서 (R)', 'Shuffle (R)'),
                      isSelected: c.shuffled,
                      style: IconButton.styleFrom(
                        backgroundColor: c.shuffled
                            ? (_fullscreen
                                  ? const Color(0xff454549)
                                  : const Color(0xffe2e1df))
                            : Colors.transparent,
                      ),
                      onPressed: c.toggleShuffle,
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 94,
                      child: TextField(
                        focusNode: _intervalFocus,
                        controller: _intervalText,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onSubmitted: (_) => _commitInterval(),
                        onTapOutside: (_) => _commitInterval(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                        decoration: InputDecoration(
                          semanticCounterText: t('사진 표시 간격', 'Photo interval'),
                          isDense: true,
                          suffixIconConstraints: const BoxConstraints.tightFor(
                            width: 26,
                            height: 36,
                          ),
                          suffixIcon: Column(
                            children: [
                              _intervalArrow(1, Icons.keyboard_arrow_up),
                              _intervalArrow(-1, Icons.keyboard_arrow_down),
                            ],
                          ),
                          suffixText: t('초', 's'),
                          suffixStyle: TextStyle(fontSize: 11, color: _muted),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 9,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: BorderSide(color: _rule),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(7),
                            borderSide: const BorderSide(
                              color: Color(0xff0071e3),
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: t('전체화면 (F / Esc)', 'Fullscreen (F / Esc)'),
                      onPressed: () => _setFullscreen(!_fullscreen),
                      icon: Icon(
                        _fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
