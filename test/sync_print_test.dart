import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image/image.dart' as img;
import 'package:studynote/models/models.dart';
import 'package:studynote/services/print_pdf_service.dart';
import 'package:studynote/services/sync_service.dart';

AppSettings syncSettings() => AppSettings(
  syncEnabled: true,
  syncUrl: 'https://example.supabase.co',
  syncAnonKey: 'anon-key',
);

void main() {
  group('sync', () {
    test('upload upserts row main with merge-duplicates', () async {
      late http.Request captured;
      final client = MockClient((req) async {
        captured = req;
        return http.Response('', 201);
      });
      final lib = Library(notes: [Note(title: '数学')]);
      await SyncService(client: client).upload(syncSettings(), lib);
      expect(captured.method, 'POST');
      expect(
        captured.url.toString(),
        'https://example.supabase.co/rest/v1/studynote_library',
      );
      expect(captured.headers['apikey'], 'anon-key');
      expect(
        captured.headers['Prefer'],
        contains('resolution=merge-duplicates'),
      );
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['id'], 'main');
      expect((body['data'] as Map)['notes'], hasLength(1));
      expect(body['updated_at'], isNotNull);
    });

    test('download parses row and empty result', () async {
      final lib = Library(notes: [Note(title: '英語')]);
      final client = MockClient((req) async {
        expect(req.url.query, contains('id=eq.main'));
        return http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {'data': lib.toJson(), 'updated_at': '2026-12-13T00:00:00Z'},
            ]),
          ),
          200,
        );
      });
      final result = await SyncService(client: client).download(syncSettings());
      expect(result!.library.notes.single.title, '英語');
      expect(result.updatedAt, isNotNull);

      final empty = MockClient((_) async => http.Response('[]', 200));
      expect(await SyncService(client: empty).download(syncSettings()), isNull);
    });

    test('disabled or unconfigured sync throws without network', () async {
      final client = MockClient((_) async => fail('network must not run'));
      expect(
        () => SyncService(client: client).upload(AppSettings(), Library()),
        throwsStateError,
      );
      expect(
        () =>
            SyncService(client: client)
                .download(AppSettings(syncEnabled: true)),
        throwsStateError,
      );
    });

    test('server error surfaces as StateError', () async {
      final client = MockClient((_) async => http.Response('nope', 404));
      expect(
        () => SyncService(client: client).upload(syncSettings(), Library()),
        throwsStateError,
      );
    });
  });

  group('print pdf', () {
    Uint8List samplePng() {
      final image = img.Image(width: 60, height: 80);
      img.fill(image, color: img.ColorRgb8(240, 230, 200));
      img.drawLine(
        image,
        x1: 5,
        y1: 10,
        x2: 55,
        y2: 10,
        color: img.ColorRgb8(20, 20, 20),
        thickness: 3,
      );
      return Uint8List.fromList(img.encodePng(image));
    }

    test('processImage monochrome produces grayscale jpeg', () {
      final out = PrintPdfService.processImage(
        samplePng(),
        monochrome: true,
        contrast: true,
      );
      final decoded = img.decodeImage(out)!;
      final px = decoded.getPixel(30, 40);
      expect(px.r, px.g);
      expect(px.g, px.b);
    });

    test('buildPdf makes one A4 page per image', () async {
      final dir = await Directory.systemTemp.createTemp('print_pdf_test');
      addTearDown(() => dir.delete(recursive: true));
      final files = <File>[];
      for (var i = 0; i < 2; i++) {
        final f = File('${dir.path}/p$i.png');
        await f.writeAsBytes(samplePng());
        files.add(f);
      }
      final bytes = await PrintPdfService.buildPdf(files, monochrome: true);
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final text = String.fromCharCodes(bytes);
      expect('MediaBox'.allMatches(text).length, greaterThanOrEqualTo(2));
    });
  });

  group('models', () {
    test('new settings round-trip, old JSON (incl. removed AI keys) loads', () {
      final lib = Library(
        settings: AppSettings(
          biometricUnlockEnabled: true,
          syncEnabled: true,
          syncUrl: 'https://x.supabase.co',
          syncAnonKey: 'k',
          lastSyncAt: DateTime(2026, 12, 13, 12),
        ),
        recordings: [
          Recording(
            title: '録音',
            path: '/tmp/a.m4a',
            createdAt: DateTime(2026, 12, 13),
            transcript: '今日は二次関数をやります',
          ),
        ],
      );
      final restored = Library.fromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(lib.toJson())) as Map),
      );
      expect(restored.settings.biometricUnlockEnabled, isTrue);
      expect(restored.settings.syncEnabled, isTrue);
      expect(restored.settings.syncUrl, 'https://x.supabase.co');
      expect(restored.settings.lastSyncAt, DateTime(2026, 12, 13, 12));
      expect(restored.recordings.single.transcript, '今日は二次関数をやります');

      // Old data may still contain removed AI settings keys; they are
      // ignored and the rest must load normally.
      final old = Library.fromJson({
        'settings': <String, dynamic>{
          'aiEnabled': true,
          'aiApiKey': 'sk-old',
          'aiModel': 'gpt-4o-mini',
          'aiTranscribeModel': 'whisper-1',
        },
        'recordings': [
          {'title': '旧録音', 'path': '/tmp/b.m4a'},
        ],
      });
      expect(old.settings.themeId, 'soda');
      expect(old.settings.biometricUnlockEnabled, isFalse);
      expect(old.settings.syncEnabled, isFalse);
      expect(old.settings.lastSyncAt, isNull);
      expect(old.recordings.single.transcript, '');
    });
  });
}
