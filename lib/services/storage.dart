import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

/// Local-first persistence. The whole library lives in one JSON document
/// written atomically (tmp file + rename, previous version kept as .bak),
/// so a crash or force-quit mid-save cannot destroy notes. Imported PDFs
/// and images are copied into the app documents folder and never modified.
class Storage {
  Storage({Directory? rootOverride}) : _rootOverride = rootOverride;
  final Directory? _rootOverride;
  Directory? _root;

  Future<Directory> root() async {
    if (_root != null) return _root!;
    final base = _rootOverride ?? await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/studynote');
    await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<File> _libraryFile() async =>
      File('${(await root()).path}/library.json');

  Future<Library> load() async {
    final file = await _libraryFile();
    if (!await file.exists()) return Library();
    try {
      final text = await file.readAsString();
      return Library.fromJson(
        Map<String, dynamic>.from(jsonDecode(text) as Map),
      );
    } catch (_) {
      // Fall back to the backup rather than starting empty.
      final bak = File('${file.path}.bak');
      if (await bak.exists()) {
        try {
          final text = await bak.readAsString();
          return Library.fromJson(
            Map<String, dynamic>.from(jsonDecode(text) as Map),
          );
        } catch (_) {}
      }
      return Library();
    }
  }

  Future<void> _saveChain = Future.value();

  /// Saves are serialized so rapid autosaves cannot interleave.
  Future<void> save(Library library) {
    // Snapshot the map now (so later edits cannot leak into this save),
    // but run the expensive JSON encoding on a background isolate so a
    // large library never janks the editor while writing.
    final map = library.toJson();
    _saveChain = _saveChain.then((_) async {
      final snapshot = await compute(jsonEncode, map);
      final file = await _libraryFile();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(snapshot, flush: true);
      if (await file.exists()) {
        await file.copy('${file.path}.bak');
      }
      await tmp.rename(file.path);
    });
    return _saveChain;
  }

  /// Copy an imported file (PDF/image) into app storage; returns its path.
  Future<String> importFile(String sourcePath, String kind) async {
    final dir = Directory('${(await root()).path}/$kind');
    await dir.create(recursive: true);
    final ext = sourcePath.contains('.')
        ? sourcePath.substring(sourcePath.lastIndexOf('.'))
        : '';
    final dest = File('${dir.path}/${newId()}$ext');
    await File(sourcePath).copy(dest.path);
    return dest.path;
  }

  Future<String> importBytes(List<int> bytes, String kind, String ext) async {
    final dir = Directory('${(await root()).path}/$kind');
    await dir.create(recursive: true);
    final dest = File('${dir.path}/${newId()}$ext');
    await dest.writeAsBytes(bytes, flush: true);
    return dest.path;
  }

  Future<File> exportFile(String name) async {
    final dir = Directory('${(await root()).path}/exports');
    await dir.create(recursive: true);
    final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return File('${dir.path}/$safe');
  }
}
