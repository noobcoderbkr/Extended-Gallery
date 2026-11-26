import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'backend.dart';

class GalleryController extends ChangeNotifier {
  GalleryController(this.backend, {Random? random})
    : _random = random ?? Random() {
    _errors = backend.errors.listen((error) {
      ready = false;
      playing = false;
      busy = false;
      _timer?.cancel();
      problem = 'engine';
      _notify();
    });
  }
  final GalleryBackend backend;
  final Random _random;
  late final StreamSubscription<BackendException> _errors;
  List<String> folders = [];
  List<GalleryFile> files = [];
  List<int> order = [];
  final failed = <String>{};
  final _cache = <String, Uint8List>{};
  Uint8List? image;
  String? displayedPath;
  String language = 'ko';
  String? problem;
  int folderWarnings = 0;
  int position = 0;
  bool ready = false;
  bool connecting = false;
  bool scanning = false;
  bool busy = false;
  bool playing = false;
  bool shuffled = false;
  double interval = 3;
  int _width = 1280;
  int _height = 720;
  int _generation = 0;
  int _direction = 1;
  int _loadedGeneration = -1;
  bool _rendering = false;
  bool _closed = false;
  Timer? _timer;
  Timer? _resize;
  GalleryFile? get current => order.isEmpty ? null : files[order[position]];
  bool get canNavigate => ready && !scanning && files.length > failed.length;
  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> connect() async {
    if (connecting || _closed) return;
    connecting = true;
    problem = null;
    _notify();
    try {
      await backend.start();
      language = await backend.loadLanguage();
      ready = true;
      if (folders.isNotEmpty) await loadFolders(List.of(folders));
    } catch (_) {
      ready = false;
      problem = 'engine';
    } finally {
      connecting = false;
      _notify();
    }
  }

  Future<void> setLanguage(String value) async {
    if (!['ko', 'en'].contains(value)) return;
    language = value;
    _notify();
    try {
      await backend.saveLanguage(value);
    } catch (_) {
      if (ready) problem = 'settings';
      _notify();
    }
  }

  Future<void> loadFolders(List<String> selected) async {
    if (!ready || scanning || selected.isEmpty || _closed) return;
    pause();
    scanning = true;
    problem = null;
    ++_generation;
    _notify();
    try {
      final selection = await backend.scan(selected);
      if (_closed) return;
      folders = selection.folders;
      files = selection.files;
      folderWarnings = selection.warningCount;
      order = List.generate(files.length, (index) => index);
      if (shuffled) order.shuffle(_random);
      failed.clear();
      _cache.clear();
      image = null;
      displayedPath = null;
      position = 0;
      if (files.isEmpty) problem = 'empty';
    } catch (_) {
      if (ready) problem = 'folders';
    } finally {
      scanning = false;
      if (!_closed) _requestRender();
    }
  }

  void setViewport(int width, int height) {
    width = width.clamp(1, 4096);
    height = height.clamp(1, 4096);
    if (_width == width && _height == height) return;
    _width = width;
    _height = height;
    _resize?.cancel();
    _resize = Timer(const Duration(milliseconds: 120), _requestRender);
  }

  void _requestRender() {
    if (_closed) return;
    ++_generation;
    _timer?.cancel();
    if (!ready || current == null || scanning) {
      busy = false;
      _notify();
      return;
    }
    busy = true;
    _notify();
    if (!_rendering) unawaited(_renderLatest());
  }

  Future<void> _renderLatest() async {
    _rendering = true;
    var attempts = 0;
    try {
      while (!_closed &&
          ready &&
          !scanning &&
          current != null &&
          _loadedGeneration != _generation) {
        final generation = _generation;
        final file = current!;
        final key = '${file.path}|$_width|$_height';
        try {
          if (failed.contains(file.path)) {
            throw const BackendException(
              'image_decode_failed',
              'Previously unreadable image',
            );
          }
          final bytes =
              _cache.remove(key) ??
              await backend.render(file.path, _width, _height);
          if (_closed || generation != _generation) {
            attempts = 0;
            continue;
          }
          _cache[key] = bytes;
          while (_cache.length > 3) {
            _cache.remove(_cache.keys.first);
          }
          image = bytes;
          displayedPath = file.path;
          _loadedGeneration = generation;
          busy = false;
          if (problem != 'settings' && problem != 'folders') problem = null;
          _notify();
          if (playing) _schedule();
        } catch (error) {
          if (_closed || generation != _generation) continue;
          if (error is! BackendException ||
              ![
                'image_decode_failed',
                'image_unavailable',
                'path_not_selected',
              ].contains(error.code)) {
            ready = false;
            playing = false;
            busy = false;
            problem = 'engine';
            _timer?.cancel();
            _notify();
            break;
          }
          failed.add(file.path);
          ++attempts;
          if (failed.length >= files.length || attempts >= order.length) {
            image = null;
            displayedPath = null;
            playing = false;
            busy = false;
            problem = 'unreadable';
            _loadedGeneration = _generation;
            _notify();
            break;
          }
          position = (position + _direction) % order.length;
          ++_generation;
          _notify();
        }
      }
    } finally {
      _rendering = false;
      if (!_closed &&
          ready &&
          !scanning &&
          current != null &&
          _loadedGeneration != _generation) {
        unawaited(_renderLatest());
      }
    }
  }

  void step(int direction) {
    if (!canNavigate) return;
    _direction = direction < 0 ? -1 : 1;
    if (_direction > 0 &&
        position == order.length - 1 &&
        shuffled &&
        order.length > 1) {
      final previous = order[position];
      order.shuffle(_random);
      if (order.first == previous) {
        final temp = order[0];
        order[0] = order[1];
        order[1] = temp;
      }
      position = 0;
    } else {
      position = (position + _direction) % order.length;
    }
    _requestRender();
  }

  void toggleShuffle() {
    final selected = current?.path;
    shuffled = !shuffled;
    order = List.generate(files.length, (index) => index);
    if (shuffled) order.shuffle(_random);
    position = selected == null
        ? 0
        : order.indexWhere((index) => files[index].path == selected);
    if (position < 0) position = 0;
    _notify();
  }

  void setInterval(double value) {
    interval = value.isFinite ? (value.clamp(1, 3600) * 10).round() / 10 : 3;
    if (playing && !busy) _schedule();
    _notify();
  }

  void togglePlayback() {
    if (playing) {
      pause();
    } else if (canNavigate) {
      playing = true;
      if (!busy) _schedule();
      _notify();
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(Duration(milliseconds: (interval * 1000).round()), () {
      if (playing && !_closed) step(1);
    });
  }

  void pause() {
    playing = false;
    _timer?.cancel();
    _notify();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _resize?.cancel();
    await _errors.cancel();
    await backend.close();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
