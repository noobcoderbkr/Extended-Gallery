import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class BackendException implements Exception {
  const BackendException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class GalleryFile {
  const GalleryFile(this.path, this.name);
  final String path;
  final String name;
}

class GallerySelection {
  const GallerySelection(this.folders, this.files, this.warningCount);
  final List<String> folders;
  final List<GalleryFile> files;
  final int warningCount;
}

abstract class GalleryBackend {
  Stream<BackendException> get errors;
  Future<void> start();
  Future<String> loadLanguage();
  Future<void> saveLanguage(String language);
  Future<GallerySelection> scan(List<String> folders);
  Future<Uint8List> render(String path, int width, int height);
  Future<void> close();
}

class PythonBackend implements GalleryBackend {
  PythonBackend({this._executable, this._arguments = const []});
  final String? _executable;
  final List<String> _arguments;
  final _errors = StreamController<BackendException>.broadcast();
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  Process? _process;
  StreamSubscription<String>? _stdout;
  StreamSubscription<List<int>>? _stderr;
  int _nextId = 0;
  bool _closing = false;
  bool _disposed = false;
  @override
  Stream<BackendException> get errors => _errors.stream;

  @visibleForTesting
  int? get processId => _process?.pid;

  @override
  Future<void> start() async {
    if (_disposed) {
      throw const BackendException('closed', 'The image engine is closed.');
    }
    if (_process != null) return;
    _closing = false;
    String executable;
    List<String> arguments;
    if (_executable != null) {
      executable = _executable;
      arguments = _arguments;
    } else {
      final bundled = File(
        '${File(Platform.resolvedExecutable).parent.path}'
        '${Platform.pathSeparator}backend${Platform.pathSeparator}gallery_worker.exe',
      );
      const devPython = String.fromEnvironment('GALLERY_PYTHON');
      const devWorker = String.fromEnvironment('GALLERY_WORKER');
      if (bundled.existsSync()) {
        executable = bundled.absolute.path;
        arguments = const [];
      } else if (!kReleaseMode &&
          devPython.isNotEmpty &&
          devWorker.isNotEmpty) {
        executable = File(devPython).absolute.path;
        arguments = [File(devWorker).absolute.path];
      } else {
        throw const BackendException(
          'missing_worker',
          'The bundled image engine is missing. Extract the entire app ZIP.',
        );
      }
    }
    final process = await Process.start(
      executable,
      arguments,
      runInShell: false,
      environment: const {'PYTHONIOENCODING': 'utf-8', 'PYTHONUTF8': '1'},
    );
    _process = process;
    _stdout = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          _readResponse,
          onError: (Object _) => _fail(
            const BackendException(
              'protocol_error',
              'The image engine returned invalid data.',
            ),
          ),
        );
    // Always drain both pipes; never log photo paths or diagnostics.
    _stderr = process.stderr.listen((_) {});
    unawaited(
      process.exitCode.then((_) {
        if (identical(_process, process)) {
          _fail(
            const BackendException(
              'worker_exited',
              'The image engine stopped. Please reconnect.',
            ),
          );
        }
      }),
    );
    final ping = await _request('ping', const {});
    if (ping['protocol'] != 1) {
      const error = BackendException(
        'protocol_version',
        'Unsupported image engine version.',
      );
      _fail(error);
      throw error;
    }
  }

  void _readResponse(String line) {
    try {
      if (line.length > 64 * 1024 * 1024) throw const FormatException();
      final value = jsonDecode(line);
      if (value is! Map<String, dynamic> || value['id'] is! int) {
        throw const FormatException();
      }
      final pending = _pending.remove(value['id']);
      if (pending == null) return;
      if (value['ok'] == true && value['result'] is Map) {
        pending.complete(Map<String, dynamic>.from(value['result'] as Map));
      } else {
        final error = value['error'];
        pending.completeError(
          BackendException(
            error is Map ? '${error['code']}' : 'operation_failed',
            error is Map
                ? '${error['message']}'
                : 'The image operation failed.',
          ),
        );
      }
    } catch (_) {
      _fail(
        const BackendException(
          'protocol_error',
          'The image engine returned invalid data.',
        ),
      );
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    Map<String, Object?> params,
  ) {
    final process = _process;
    if (process == null || _closing) {
      return Future.error(
        const BackendException(
          'not_connected',
          'The image engine is not connected.',
        ),
      );
    }
    final id = ++_nextId;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    final result = completer.future
        .timeout(
          const Duration(seconds: 45),
          onTimeout: () {
            _pending.remove(id);
            _fail(
              const BackendException(
                'timeout',
                'The image engine took too long. Please reconnect.',
              ),
            );
            throw const BackendException(
              'timeout',
              'The image engine took too long. Please reconnect.',
            );
          },
        )
        .whenComplete(() => _pending.remove(id));
    try {
      process.stdin.writeln(
        jsonEncode({'id': id, 'method': method, 'params': params}),
      );
    } catch (_) {
      _fail(
        const BackendException(
          'write_failed',
          'Could not contact the image engine.',
        ),
      );
    }
    return result;
  }

  void _fail(BackendException error) {
    final process = _process;
    _process = null;
    process?.kill();
    final pending = _pending.values.toList();
    _pending.clear();
    for (final request in pending) {
      if (!request.isCompleted) request.completeError(error);
    }
    if (!_closing && !_errors.isClosed) _errors.add(error);
  }

  @override
  Future<String> loadLanguage() async {
    final result = await _request('load_settings', const {});
    return result['language'] == 'en' ? 'en' : 'ko';
  }

  @override
  Future<void> saveLanguage(String language) async {
    await _request('save_settings', {'language': language});
  }

  @override
  Future<GallerySelection> scan(List<String> folders) async {
    final result = await _request('scan', {'folders': folders});
    return GallerySelection(
      List<String>.from(result['folders'] as List),
      (result['files'] as List).map((entry) {
        final file = entry as Map;
        return GalleryFile(file['path'] as String, file['name'] as String);
      }).toList(),
      (result['errors'] as List).length,
    );
  }

  @override
  Future<Uint8List> render(String path, int width, int height) async {
    final result = await _request('render', {
      'path': path,
      'width': width,
      'height': height,
    });
    return base64Decode(result['png'] as String);
  }

  @override
  Future<void> close() async {
    if (_disposed) return;
    _closing = true;
    _disposed = true;
    final process = _process;
    if (process != null) {
      await process.stdin.close().catchError((Object _) {});
      try {
        await process.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        process.kill();
      }
    }
    _fail(const BackendException('closed', 'The image engine is closed.'));
    await _stdout?.cancel();
    await _stderr?.cancel();
    await _errors.close();
  }
}
