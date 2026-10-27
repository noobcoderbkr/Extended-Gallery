import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:extended_gallery/backend.dart';

class FakeBackend implements GalleryBackend {
  final errorEvents = StreamController<BackendException>.broadcast();
  final gates = <String, Completer<Uint8List>>{};
  final calls = <String>[];
  final broken = <String>{};
  List<GalleryFile> files = const [];
  String language = 'ko';
  final scans = <List<String>>[];
  bool failScan = false;
  int starts = 0;
  bool closed = false;
  Uint8List get photo => File('test/fixtures/photo.png').readAsBytesSync();
  @override
  Stream<BackendException> get errors => errorEvents.stream;
  @override
  Future<void> start() async {
    starts++;
  }

  @override
  Future<String> loadLanguage() async => language;
  @override
  Future<void> saveLanguage(String value) async {
    language = value;
  }

  @override
  Future<GallerySelection> scan(List<String> folders) async {
    scans.add(List.of(folders));
    if (failScan) throw const BackendException('folders', 'Unavailable');
    return GallerySelection(List.of(folders), files, 0);
  }

  @override
  Future<Uint8List> render(String path, int width, int height) async {
    calls.add(path);
    if (broken.contains(path)) {
      throw const BackendException('image_decode_failed', 'Corrupt image');
    }
    if (gates.containsKey(path)) return gates[path]!.future;
    return photo;
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    await errorEvents.close();
  }
}
