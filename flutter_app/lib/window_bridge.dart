import 'dart:async';

import 'package:flutter/services.dart';

class WindowBridge {
  const WindowBridge();
  static const _channel = MethodChannel('extended_gallery/window');
  void onClose(Future<void> Function() callback) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'closeRequested') await callback();
    });
  }

  Future<List<String>> chooseFolders(String title) async =>
      (await _channel.invokeListMethod<String>('chooseFolders', {
        'title': title,
      })) ??
      [];
  Future<void> setFullscreen(bool value) =>
      _channel.invokeMethod('setFullscreen', value);
  Future<void> destroy() => _channel.invokeMethod('destroy');
  Future<bool> windowIconReady() async =>
      await _channel.invokeMethod<bool>('windowIconReady') ?? false;
}
