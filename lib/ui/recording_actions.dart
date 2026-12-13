import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

import '../models/models.dart';
import '../services/library_provider.dart';

/// Shared recording start/save helpers used by both the recording tab
/// and the note editor, so editor recordings land in the same list.

/// Check mic permission and start recording to a new file.
/// Returns the file path, or null (with a snackbar) if not permitted.
/// Recording only ever starts from an explicit user action.
Future<String?> beginRecording(
  BuildContext context,
  WidgetRef ref,
  AudioRecorder recorder,
) async {
  if (!await recorder.hasPermission()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('マイクの許可が必要です。端末の設定で許可してください')),
      );
    }
    return null;
  }
  final root = await ref.read(storageProvider).root();
  final dir = Directory('${root.path}/recordings');
  await dir.create(recursive: true);
  final path = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.m4a';
  await recorder.start(const RecordConfig(), path: path);
  return path;
}

/// Insert a finished recording at the top of the library list.
Recording saveRecording(
  WidgetRef ref, {
  required String title,
  required String path,
  required DateTime startedAt,
  required int seconds,
}) {
  final rec = Recording(
    title: title,
    path: path,
    createdAt: startedAt,
    seconds: seconds,
  );
  ref.read(libraryProvider.notifier).mutate((lib) {
    lib.recordings.insert(0, rec);
  });
  return rec;
}

String fmtClock(DateTime t) =>
    '${t.month}/${t.day} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
