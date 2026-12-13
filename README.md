# StudyNotes ― 総合学習ノートアプリ

中学生・高校生向けの総合学習ノートアプリ。Goodnotes / Notability を参考に、手書きノート・PDF教材への余白追加・暗記カード・赤シート・学習タイマーを1つのオフライン対応モバイルアプリに統合します。

- 対象: iPhone / iPad / Android スマートフォン / Android タブレット
- 技術: Flutter + Dart、Riverpod、ベクターベース独自手書きエンジン（`lib/ink/`、将来 PencilKit 等へ差し替え可能な独立モジュール）、PDF描画は PDFium ベースの pdfrx、ローカル保存は原子書き込みJSON（将来 Drift/SQLite へ移行可能なデータモデル）

## 現在の状態（Phase 1〜5 実装済み、2026-12-14 監査）

### 実装済み
- **ノート管理**: 階層フォルダ（色自由）、タグ、お気に入り、ゴミ箱、検索（ノート・カード・録音）、表紙デザイン6種、着せ替えテーマ6種（淡色）、文字/背景色・背景画像、自動保存（原子書き込み＋バックアップ）
- **Chrome風マルチタブ＋画面分割**: 固定・複製・グループ・検索・閉じたタブ復元・セッション復元、2〜4分割・比率変更・同期切替
- **手書き**: 6種ペン（質感の違い明確化）、筆圧・傾き、図形自動修正（ホールド補正）、投げ縄（変形・スマート操作）、定規・コンパス・分度器・三角定規、拡大筆記ウィンドウ、無限キャンバス
- **用紙**: 教科別44種＋追加分、ページ単位管理、一括変更、カスタム用紙メーカー（背景画像対応）、部分テンプレート（ドラッグ移動）、原稿用紙（400マス・禁則処理・自動ページ追加）
- **PDF教材＋余白**: 左右上下余白、非破壊、余白込み書き出し、プリント画像→PDF、PDF編集（色調整・切り抜き）
- **学習**: 暗記カード（教科/単元フォルダ、FSRS、CSV貼り付け/ファイル取込・書き出し、OCR作成は暗記欄から全教科対応）、赤シート（色指定・マーカー）、タイマー/アラーム（音12種）、カレンダー（祝日・ラベル・毎週予定）、分析（フォルダ別円グラフ）、問題オブジェクト・演習・解答履歴、レイヤー、表示モード
- **専門ツール**: 関数/統計グラフ、周期表・化学計算、物理、生物・地学、社会、音楽、国語、漢字辞書、英単語辞書、読み上げ（OS標準TTS）、数式エディター・数式計算、類題生成、図表。ツールタブは教科別セクション＋カテゴリチップ・お気に入り・最近使用・検索で整理し「準備中」なし。ノート画面ではツールバー「ツール」から選ぶとフローティングウィンドウ（移動・サイズ変更・最小化・最大化・複数同時・中身ズーム）で開き、筆記しながら使える。描画系ツールはピンチ／ボタン／ホイールでズーム可能
- **オブジェクト連携**: 同期リンクでページ間同期、数式→グラフ、表→統計グラフ、化学式→分子量を自動更新（循環参照防止）
- **その他**: 録音（ノート内録音・手書き同期）、アプリ内ChatGPT（有料AI API不使用。Android/iOS/macOSはWebView、WindowsはWebView2（webview_windows）でノート上のウィンドウ内でも使用可。WebView2ランタイムが無い場合は理由表示＋ブラウザ代替）、ロック（PIN/生体、初期オフ）、Supabase同期（初期オフ）、手書き認識・美文字（ML Kit、Android/iOS）

### 検証済み
- `flutter analyze`: エラー0（info/warningのみ）
- `flutter test`: 全件合格（Phase 5監査で複数回確認。旧JSON互換・主要画面表示テスト含む）

### 未検証 / 制約（完成扱いにしていません）
- 実機（iPad + Apple Pencil / Android + S Pen / Windows）での遅延・操作感、カメラ・マイク・生体認証、ChatGPTログイン
- アラームはアプリ起動中のみ鳴動（OS通知は未実装）
- 手書き認識・OCRはAndroid/iOSのみ（ML KitモデルDLが必要な場合あり）
- データ保存は原子書き込みJSON（Drift/SQLite移行は将来）
- 他アプリからの共有シート受信、Apple Pencilダブルタップ等ネイティブ連携は未実装

## 開発環境（Windows 11）
前提: Flutter SDK（stable）、Android Studio（Android SDK + JDK 17/21）。iOSは macOS + Xcode か GitHub Actions（`.github/workflows/ci.yml` に Android APK と iOS ビルドを用意済み）。

```powershell
flutter doctor
cd studynote
flutter pub get
flutter run                 # Android端末/エミュレーター
flutter test
flutter analyze
flutter build apk --release
flutter build appbundle --release
```

iOS（macOS）: `flutter pub get` → `cd ios && pod install` → `flutter run` / `flutter build ios --release --no-codesign`

## アーキテクチャ
```
lib/
  main.dart                  入口・テーマ
  models/models.dart         データモデル（純Dart）
  ink/ink_engine.dart        手書きエンジン
  services/                  保存・Riverpod・PDF
  ui/                        ホーム / エディタ / 用紙描画 / 暗記 / タイマー / 設定
test/                        ユニット + ウィジェットテスト
```

データは端末内にのみ保存され、無断で外部送信されません。取り込んだPDF・画像はアプリ内にコピーされ、元ファイルは変更されません。

## ロードマップ
- 実機テスト（iPad/Android/Windows）と性能調整
- Drift/SQLiteへのデータ層移行
- ストア公開準備（開発者登録・審査対応）
