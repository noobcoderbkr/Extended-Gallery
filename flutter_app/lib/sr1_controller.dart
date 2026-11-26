import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:serial_port_win32/serial_port_win32.dart';

import 'gallery_controller.dart';
import 'sr1_models.dart';

abstract interface class ImageTagAnalyzer {
  Future<List<ImageTag>> analyze(String imagePath);
}

class WdImageTaggerAnalyzer implements ImageTagAnalyzer {
  const WdImageTaggerAnalyzer();

  @override
  Future<List<ImageTag>> analyze(String imagePath) async {
    final profile = Platform.environment['USERPROFILE'];
    final configuredRoot = Platform.environment['WD_IMAGE_TAGGER_DIR'];
    final root = Directory(
      configuredRoot?.trim().isNotEmpty == true
          ? configuredRoot!
          : '$profile\\Desktop\\local tag\\outputs\\WD-Tagger',
    );
    final configuredPython = Platform.environment['WD_IMAGE_TAGGER_PYTHON'];
    final python = File(
      configuredPython?.trim().isNotEmpty == true
          ? configuredPython!
          : r'C:\DD\ComfyUI_windows_portable\python_embeded\python.exe',
    );
    final script = File('${root.path}\\tagger.py');
    final model = File('${root.path}\\models\\model.onnx');
    final labels = File('${root.path}\\models\\selected_tags.csv');
    for (final required in [python, script, model, labels]) {
      if (!required.existsSync()) {
        throw StateError('WD ImageTagger 파일을 찾을 수 없습니다: ${required.path}');
      }
    }
    final output = File(
      '${Directory.systemTemp.path}\\extended-gallery-wd-'
      '${DateTime.now().microsecondsSinceEpoch}.json',
    );
    const runner = r'''
import runpy, sys
root, image, model, labels, output = sys.argv[1:]
sys.path.insert(0, root)
sys.argv = ['tagger.py', image, '--model', model, '--tags', labels,
            '--json', output, '--prefix', '', '--threshold', '0.20',
            '--character-threshold', '0.35']
runpy.run_path(root + r'\tagger.py', run_name='__main__')
''';
    try {
      final result = await Process.run(python.path, [
        '-c',
        runner,
        root.path,
        imagePath,
        model.path,
        labels.path,
        output.path,
      ]).timeout(const Duration(seconds: 90));
      if (result.exitCode != 0) {
        throw StateError('${result.stderr}'.trim());
      }
      if (!output.existsSync()) {
        throw StateError('WD ImageTagger 결과가 생성되지 않았습니다.');
      }
      final decoded = jsonDecode(await output.readAsString());
      final values = decoded is Map ? decoded['tags'] : decoded;
      if (values is! List) throw const FormatException('Missing tags list');
      return [
        for (final value in values)
          if (value case {'name': final String name, 'score': final num score})
            if (value['category'] == null || value['category'] == 0)
              ImageTag(name, score: score.toDouble()),
      ];
    } finally {
      if (output.existsSync()) await output.delete();
    }
  }
}

abstract interface class TCodeAdapter {
  String get label;
  bool get connected;
  Future<void> connect();
  Future<void> sendPosition(int position, int durationMs);
  Future<void> emergencyStop();
  Future<void> disconnect();
}

class MockTCodeAdapter implements TCodeAdapter {
  MockTCodeAdapter([this.label = '시뮬레이션']);
  @override
  final String label;
  @override
  bool connected = false;
  final sent = <String>[];
  @override
  Future<void> connect() async => connected = true;
  @override
  Future<void> sendPosition(int position, int durationMs) async {
    if (!connected) throw StateError('Not connected');
    sent.add('L0${position.toString().padLeft(4, '0')}I$durationMs');
  }

  @override
  Future<void> emergencyStop() async => connected = false;
  @override
  Future<void> disconnect() async => connected = false;
}

class SerialTCodeAdapter implements TCodeAdapter {
  SerialTCodeAdapter(this.port, {this.baudRate = 115200});
  final String port;
  final int baudRate;
  SerialPort? _serial;
  @override
  String get label => 'USB Serial ($port)';
  @override
  bool get connected => _serial?.isOpened == true;

  @override
  Future<void> connect() async {
    if (!Platform.isWindows ||
        !RegExp(r'^COM\d+$', caseSensitive: false).hasMatch(port)) {
      throw ArgumentError('Windows COM port required');
    }
    final serial = SerialPort(
      port.toUpperCase(),
      BaudRate: baudRate,
      ByteSize: 8,
      openNow: true,
    );
    try {
      if (!serial.isOpened) throw StateError('포트를 열 수 없습니다: $port');
      _serial = serial;
    } catch (_) {
      serial.close();
      rethrow;
    }
  }

  @override
  Future<void> sendPosition(int position, int durationMs) async {
    final serial = _serial;
    if (serial == null || !serial.isOpened) throw StateError('Not connected');
    final line =
        'L0${position.clamp(0, 9999).toString().padLeft(4, '0')}'
        'I${durationMs.clamp(100, 9999)}\n';
    final data = Uint8List.fromList(utf8.encode(line));
    final written = await serial.writeBytesFromUint8List(data, timeout: 500);
    if (!written) throw StateError('TCode 전송이 완료되지 않았습니다.');
  }

  @override
  Future<void> emergencyStop() async => disconnect();
  @override
  Future<void> disconnect() async {
    final serial = _serial;
    _serial = null;
    if (serial != null) {
      if (serial.isOpened) serial.close();
    }
  }
}

class BluetoothSppTCodeAdapter extends SerialTCodeAdapter {
  BluetoothSppTCodeAdapter(super.port) : super(baudRate: 115200);

  @override
  String get label => 'Bluetooth SPP · FUNOSR ($port)';
}

class Sr1Controller extends ChangeNotifier {
  Sr1Controller(
    this.gallery, {
    ImageTagAnalyzer? analyzer,
    TCodeAdapter? adapter,
  }) : analyzer = analyzer ?? const WdImageTaggerAnalyzer(),
       _adapterOverride = adapter {
    gallery.addListener(_galleryChanged);
  }
  final GalleryController gallery;
  final ImageTagAnalyzer analyzer;
  final _cache = <String, Sr1Analysis>{};
  final _inFlight = <String, Future<Sr1Analysis>>{};
  final _failedAutomaticAnalyses = <String>{};
  final TCodeAdapter? _adapterOverride;
  TCodeAdapter _adapter = MockTCodeAdapter();
  Timer? _motionTimer;
  String? _observedPath;
  bool _analyzingAutomatically = false;
  int _motionGeneration = 0;
  int _rangeGeneration = 0;
  bool _wasReadyForMotion = false;
  bool _disposed = false;
  double _motionPhase = 0;
  int _motionCycle = 0;
  bool _motionSending = false;
  Sr1Analysis? _previousMotion;
  DateTime? _motionTransitionStarted;
  DateTime? _lastCommand;
  double _lastPosition = .5;
  bool enabled = false;
  bool emergencyStopped = false;
  bool connecting = false;
  bool testingRange = false;
  bool recognizingCurrent = false;
  String? error;
  String? diagnostic;
  RangeValuesLike range = const RangeValuesLike(20, 80);
  int minimumBpm = 12;
  int maximumBpm = 45;
  double irregularityScale = .55;
  Sr1ConnectionKind connectionKind = Sr1ConnectionKind.usbSerial;
  String serialPort = 'COM3';
  String bluetoothPort = 'COM5';
  int serialBaudRate = 115200;
  Sr1Analysis current = Sr1Analysis.fallback;
  Sr1Analysis get next => _cache[nextPath] ?? Sr1Analysis.fallback;

  bool get connected => _adapter.connected;
  String get connectionLabel => _adapter.label;
  String? get currentPath => gallery.displayedPath;
  String? get nextPath => _nextGalleryPath();
  bool get automaticMotionActive =>
      enabled &&
      connected &&
      !emergencyStopped &&
      !testingRange &&
      galleryReadyForMotion;
  bool get galleryReadyForMotion =>
      gallery.displayedPath != null &&
      gallery.image != null &&
      gallery.playing &&
      !gallery.scanning;
  List<String> get availableSerialPorts => SerialPort.getAvailablePorts();

  void refreshSerialPorts() {
    final ports = availableSerialPorts;
    if (ports.isNotEmpty && !ports.contains(serialPort)) {
      serialPort = ports.first;
    }
    notifyListeners();
  }

  void refreshBluetoothPorts() {
    final ports = availableSerialPorts;
    if (ports.isNotEmpty && !ports.contains(bluetoothPort)) {
      bluetoothPort = ports.contains('COM5') ? 'COM5' : ports.first;
    }
    notifyListeners();
  }

  void setEnabled(bool value) {
    enabled = value;
    if (!value) {
      unawaited(stop(requireManualResume: false));
    } else if (!emergencyStopped) {
      _failedAutomaticAnalyses.clear();
      _galleryChanged();
      _restartMotion();
    }
    notifyListeners();
  }

  void setRange(double start, double end) {
    final minimum = start.clamp(0.0, 100.0);
    range = RangeValuesLike(minimum, end.clamp(minimum, 100.0));
    notifyListeners();
  }

  void setMaximumBpm(int value) {
    maximumBpm = value.clamp(minimumBpm, 80);
    if (enabled) _restartMotion();
    notifyListeners();
  }

  void setMinimumBpm(int value) {
    minimumBpm = value.clamp(8, maximumBpm);
    if (enabled) _restartMotion();
    notifyListeners();
  }

  void setBpmRange(int minimum, int maximum) {
    minimumBpm = minimum.clamp(8, 80);
    maximumBpm = maximum.clamp(minimumBpm, 80);
    if (enabled) _restartMotion();
    notifyListeners();
  }

  void setIrregularity(double value) {
    irregularityScale = value.clamp(0, 1);
    notifyListeners();
  }

  void setConnectionKind(Sr1ConnectionKind value) {
    if (connecting || connectionKind == value) return;
    if (connected) unawaited(disconnect());
    connectionKind = value;
    notifyListeners();
  }

  Future<void> connect() async {
    if (connecting || connected) return;
    connecting = true;
    final generation = _rangeGeneration;
    error = null;
    notifyListeners();
    try {
      _adapter =
          _adapterOverride ??
          switch (connectionKind) {
            Sr1ConnectionKind.usbSerial => SerialTCodeAdapter(
              serialPort,
              baudRate: serialBaudRate,
            ),
            Sr1ConnectionKind.bluetoothSpp => BluetoothSppTCodeAdapter(
              bluetoothPort,
            ),
          };
      await _adapter.connect();
      if (_disposed || generation != _rangeGeneration) {
        await _adapter.disconnect();
        return;
      }
      diagnostic = '${_adapter.label} 연결됨';
      if (enabled && !emergencyStopped) _restartMotion();
    } catch (exception) {
      error = '$exception';
    } finally {
      connecting = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> testStrokeRange() async {
    if (testingRange || emergencyStopped) return;
    if (!connected) {
      error = '먼저 장치를 연결해 주세요.';
      notifyListeners();
      return;
    }
    testingRange = true;
    error = null;
    diagnostic = '범위 테스트: 아래 위치로 이동 중';
    _motionTimer?.cancel();
    ++_motionGeneration;
    final generation = ++_rangeGeneration;
    final adapter = _adapter;
    bool isActive() => generation == _rangeGeneration && adapter.connected;
    notifyListeners();
    try {
      final low = (range.start / 100 * 9999).round();
      final high = (range.end / 100 * 9999).round();
      await adapter.sendPosition(low, 1000);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!isActive()) return;
      diagnostic = '범위 테스트: 위 위치로 이동 중';
      notifyListeners();
      await adapter.sendPosition(high, 1800);
      await Future<void>.delayed(const Duration(milliseconds: 1900));
      if (!isActive()) return;
      diagnostic = '범위 테스트 완료';
    } catch (exception) {
      if (generation == _rangeGeneration) {
        await disconnect();
        if (!_disposed) {
          error = '범위 테스트 실패: $exception';
          notifyListeners();
        }
      }
    } finally {
      if (generation == _rangeGeneration && !_disposed) {
        testingRange = false;
        _restartMotion();
        notifyListeners();
      }
    }
  }

  Future<void> recognizeCurrentImage() async {
    if (recognizingCurrent) return;
    final path = gallery.displayedPath;
    if (path == null) {
      error = '먼저 갤러리 이미지를 열어 주세요.';
      notifyListeners();
      return;
    }
    recognizingCurrent = true;
    error = null;
    diagnostic = '현재 이미지 분석 중: ${gallery.current?.name ?? path}';
    notifyListeners();
    try {
      final result = await _analyzePath(path);
      if (_disposed || gallery.displayedPath != path) return;
      _useCurrentAnalysis(result);
      diagnostic = '현재 이미지 분석 완료';
    } catch (exception) {
      if (_disposed || gallery.displayedPath != path) return;
      error = '이미지 인식 실패: $exception';
    } finally {
      recognizingCurrent = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _motionTimer?.cancel();
    ++_motionGeneration;
    ++_rangeGeneration;
    testingRange = false;
    emergencyStopped = true;
    try {
      await _adapter.disconnect();
    } finally {
      error = '연결이 끊겨 정지했습니다. 수동 재개가 필요합니다.';
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> stop({bool requireManualResume = true}) async {
    _motionTimer?.cancel();
    ++_motionGeneration;
    ++_rangeGeneration;
    testingRange = false;
    if (requireManualResume) {
      emergencyStopped = true;
      diagnostic = '비상정지됨. 장치 연결과 수동 재개를 확인해 주세요.';
    }
    try {
      await _adapter.emergencyStop();
    } catch (_) {}
    if (!_disposed) notifyListeners();
  }

  void resume() {
    emergencyStopped = false;
    error = null;
    if (enabled) _restartMotion();
    notifyListeners();
  }

  void _galleryChanged() {
    final ready = galleryReadyForMotion;
    final resumed = ready && !_wasReadyForMotion;
    _wasReadyForMotion = ready;
    if (!ready) {
      _motionTimer?.cancel();
      ++_motionGeneration;
    }
    final path = gallery.displayedPath;
    final changed = path != _observedPath;
    if (changed) {
      _observedPath = path;
      _useCurrentAnalysis(_cache[path] ?? Sr1Analysis.fallback);
    } else if (_cache[path] case final result? when enabled) {
      _useCurrentAnalysis(result);
    }
    if (ready && (resumed || changed)) _restartMotion();
    if (enabled && !_analyzingAutomatically) unawaited(_analyzeAutomatically());
    notifyListeners();
  }

  String? _nextGalleryPath() {
    if (gallery.order.length < 2) return null;
    final nextPosition = (gallery.position + 1) % gallery.order.length;
    return gallery.files[gallery.order[nextPosition]].path;
  }

  void _useCurrentAnalysis(Sr1Analysis result) {
    if (identical(current, result)) return;
    _previousMotion = current;
    _motionTransitionStarted = DateTime.now();
    current = result;
  }

  Future<Sr1Analysis> _analyzePath(String path) => _inFlight.putIfAbsent(
    path,
    () => _readAnalysis(path).whenComplete(() {
      _inFlight.remove(path);
    }),
  );

  Future<Sr1Analysis> _readAnalysis(String path) async {
    final tags = await analyzer.analyze(path);
    final result = generateMotionFromTags(tags, imageKey: path);
    _cache.remove(path);
    _cache[path] = result;
    if (_cache.length > 32) _cache.remove(_cache.keys.first);
    _failedAutomaticAnalyses.remove(path);
    return result;
  }

  Future<void> _analyzeAutomatically() async {
    _analyzingAutomatically = true;
    try {
      while (enabled && !_disposed) {
        final candidates = [currentPath, nextPath].whereType<String>();
        final path = candidates
            .where(
              (path) =>
                  !_cache.containsKey(path) &&
                  !_failedAutomaticAnalyses.contains(path),
            )
            .firstOrNull;
        if (path == null) return;
        try {
          final result = await _analyzePath(path);
          if (_disposed || !enabled) return;
          if (path == currentPath) _useCurrentAnalysis(result);
        } catch (_) {
          _failedAutomaticAnalyses.add(path);
          if (_failedAutomaticAnalyses.length > 32) {
            _failedAutomaticAnalyses.remove(_failedAutomaticAnalyses.first);
          }
          if (_disposed || !enabled) return;
          if (path == currentPath || path == nextPath) {
            error = 'WD ImageTagger 분석 실패: 기본 패턴을 사용합니다.';
          }
        }
        if (path == currentPath || path == nextPath) notifyListeners();
      }
    } finally {
      _analyzingAutomatically = false;
    }
  }

  void _restartMotion() {
    _motionTimer?.cancel();
    final generation = ++_motionGeneration;
    if (!automaticMotionActive) return;
    final intervalMs = _nextMotionIntervalMs();
    // Send the first point immediately. Waiting for the first periodic tick
    // created a visible pause whenever the displayed image changed.
    unawaited(_sendMotionStep(generation, intervalMs));
    _scheduleNextMotionStep(generation);
  }

  int _nextMotionIntervalMs() {
    double duration(Sr1Analysis analysis) => analysis.stepDurationMs(
      _motionCycle,
      irregularityScale,
      minimumBpm,
      maximumBpm,
    );
    final previous = _previousMotion;
    final blend = _transitionProgress();
    final target = duration(current);
    return (previous == null
            ? target
            : duration(previous) * (1 - blend) + target * blend)
        .round();
  }

  double _transitionProgress() {
    final started = _motionTransitionStarted;
    if (started == null) return 1;
    return DateTime.now().difference(started).inMilliseconds.clamp(0, 1600) /
        1600;
  }

  void _scheduleNextMotionStep(int generation) {
    if (generation != _motionGeneration || !automaticMotionActive) return;
    final intervalMs = _nextMotionIntervalMs();
    _motionTimer = Timer(Duration(milliseconds: intervalMs), () async {
      await _sendMotionStep(generation, intervalMs);
      if (generation == _motionGeneration && automaticMotionActive) {
        _scheduleNextMotionStep(generation);
      }
    });
  }

  Future<void> _sendMotionStep(int generation, int intervalMs) async {
    if (generation != _motionGeneration || !automaticMotionActive) return;
    if (_motionSending) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (generation == _motionGeneration) {
        return _sendMotionStep(generation, intervalMs);
      }
      return;
    }
    _motionSending = true;
    try {
      final advanced = _motionPhase + .25;
      if (advanced >= 1) _motionCycle++;
      _motionPhase = advanced % 1;
      final currentRaw = current.motion
          .position(_motionPhase, irregularityScale, cycle: _motionCycle)
          .clamp(0.0, 1.0);
      final previous = _previousMotion;
      var raw = currentRaw;
      if (previous != null) {
        final blend = _transitionProgress();
        final previousRaw = previous.motion.position(
          _motionPhase,
          irregularityScale,
          cycle: _motionCycle,
        );
        raw = previousRaw * (1 - blend) + currentRaw * blend;
        if (blend >= 1) {
          _previousMotion = null;
          _motionTransitionStarted = null;
        }
      }
      final target = (range.start + raw * (range.end - range.start)) / 100;
      final now = DateTime.now();
      final elapsed = max(
        1,
        now.difference(_lastCommand ?? now).inMilliseconds,
      );
      final maxDelta = min(
        .18,
        elapsed / 1000 * .65,
      ); // speed + acceleration guard
      final safe = target.clamp(
        _lastPosition - maxDelta,
        _lastPosition + maxDelta,
      );
      _lastPosition = safe;
      _lastCommand = now;
      await _adapter.sendPosition((safe * 9999).round(), intervalMs);
    } catch (_) {
      await disconnect();
    } finally {
      _motionSending = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_rangeGeneration;
    ++_motionGeneration;
    gallery.removeListener(_galleryChanged);
    _motionTimer?.cancel();
    unawaited(_adapter.disconnect());
    super.dispose();
  }
}

class RangeValuesLike {
  const RangeValuesLike(this.start, this.end);
  final double start;
  final double end;
}
