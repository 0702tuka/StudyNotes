import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/models.dart';

/// Cloud sync against the user's own Supabase project (PostgREST).
///
/// The whole library JSON is stored in one row (id = 'main') of the
/// `studynote_library` table. The URL and anon key come from settings and
/// are stored only on this device; nothing is bundled with the app.
/// Callers must confirm with the user before downloading over local data.
class SyncService {
  SyncService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const table = 'studynote_library';
  static const rowId = 'main';

  /// SQL the user runs once in the Supabase SQL editor to create the table.
  static const setupSql = '''
create table if not exists public.studynote_library (
  id text primary key,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.studynote_library enable row level security;
create policy "studynote anon access"
  on public.studynote_library
  for all
  to anon
  using (true)
  with check (true);''';

  Uri _endpoint(AppSettings s, [String query = '']) {
    final base = s.syncUrl.trim().replaceAll(RegExp(r'/$'), '');
    return Uri.parse('$base/rest/v1/$table$query');
  }

  Map<String, String> _headers(AppSettings s) => {
    'apikey': s.syncAnonKey.trim(),
    'Authorization': 'Bearer ${s.syncAnonKey.trim()}',
    'Content-Type': 'application/json',
  };

  void _checkConfig(AppSettings s) {
    if (!s.syncEnabled) {
      throw StateError('クラウド同期がオフです（設定で有効化してください）');
    }
    if (s.syncUrl.trim().isEmpty || s.syncAnonKey.trim().isEmpty) {
      throw StateError('SupabaseのURLとanonキーが未設定です（設定 → クラウド同期）');
    }
  }

  /// Upload the library, replacing the cloud copy (upsert of row 'main').
  /// Returns the sync time. On failure the local data is untouched.
  Future<DateTime> upload(AppSettings s, Library library) async {
    _checkConfig(s);
    final now = DateTime.now().toUtc();
    final res = await _client
        .post(
          _endpoint(s),
          headers: {
            ..._headers(s),
            'Prefer': 'resolution=merge-duplicates,return=minimal',
          },
          body: jsonEncode({
            'id': rowId,
            'data': library.toJson(),
            'updated_at': now.toIso8601String(),
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'アップロードに失敗しました (${res.statusCode})。URL・キー・テーブル作成を確認してください',
      );
    }
    return now.toLocal();
  }

  /// Download the cloud copy. Returns null when no row exists yet.
  /// Does not modify local data; the caller decides whether to replace.
  Future<({Library library, DateTime? updatedAt})?> download(
    AppSettings s,
  ) async {
    _checkConfig(s);
    final res = await _client
        .get(
          _endpoint(s, '?id=eq.$rowId&select=data,updated_at'),
          headers: _headers(s),
        )
        .timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw StateError(
        'ダウンロードに失敗しました (${res.statusCode})。URL・キー・テーブル作成を確認してください',
      );
    }
    final rows = jsonDecode(utf8.decode(res.bodyBytes));
    if (rows is! List || rows.isEmpty) return null;
    final row = Map<String, dynamic>.from(rows.first as Map);
    final data = row['data'];
    if (data is! Map) throw StateError('クラウドのデータ形式が不正です');
    return (
      library: Library.fromJson(Map<String, dynamic>.from(data)),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? ''),
    );
  }
}
