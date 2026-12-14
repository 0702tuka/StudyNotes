import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'storage.dart';

final storageProvider = Provider<Storage>((ref) => Storage());

class LibraryNotifier extends Notifier<Library?> {
  Timer? _debounce;

  Storage get _storage => ref.read(storageProvider);

  @override
  Library? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    state = await _storage.load();
  }

  Library get library => state ?? Library();

  /// Apply a mutation, refresh listeners, autosave (debounced).
  void mutate(void Function(Library lib) fn) {
    final lib = library;
    fn(lib);
    state = Library(
      notes: lib.notes,
      folders: lib.folders,
      cards: lib.cards,
      sessions: lib.sessions,
      exams: lib.exams,
      tasks: lib.tasks,
      events: lib.events,
      recordings: lib.recordings,
      cardUnits: lib.cardUnits,
      cardSubjects: lib.cardSubjects,
      templates: lib.templates,
      alarms: lib.alarms,
      dayLabels: lib.dayLabels,
      problems: lib.problems,
      problemSets: lib.problemSets,
      workbookProgress: lib.workbookProgress,
      settings: lib.settings,
    );
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      _storage.save(library);
    });
  }

  /// Save immediately (app pause / leaving the editor).
  Future<void> saveNow() async {
    _debounce?.cancel();
    await _storage.save(library);
  }

  /// Replace the whole library (backup restore) and save immediately.
  Future<void> replaceLibrary(Library lib) async {
    state = lib;
    await saveNow();
  }

  Note? noteById(String id) {
    for (final n in library.notes) {
      if (n.id == id) return n;
    }
    return null;
  }
}

final libraryProvider = NotifierProvider<LibraryNotifier, Library?>(
  LibraryNotifier.new,
);
