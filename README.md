# StudyNotes ― 総合学習ノートアプリ

中学生・高校生向けの総合学習ノートアプリ。Goodnotes / Notability を参考に、手書きノート・PDF教材への余白追加・暗記カード・赤シート・学習タイマーを1つのオフライン対応モバイルアプリに統合します。

- 対象: iPhone / iPad / Android スマートフォン / Android タブレット
- 技術: Flutter + Dart、Riverpod、ベクターベース独自手書きエンジン（`lib/ink/`、将来 PencilKit 等へ差し替え可能な独立モジュール）、PDF描画は PDFium ベースの pdfrx、ローカル保存は原子書き込みJSON（将来 Drift/SQLite へ移行可能なデータモデル）

## 現在の状態（Phase 1 + Phase 2/3 の一部）

### 実装済み
- **ホーム / ノート管理**: 作成・複製・削除（ゴミ箱・復元）、階層フォルダ、教科別カラー、タグ、お気に入り、最近使った、検索（タイトル・教科・タグ・テキスト）、並べ替え、表紙色、自動保存
- **手書きエンジン**: ボールペン / 万年筆 / 鉛筆 / シャープペン / 筆ペン / 蛍光ペン、筆圧・傾き取得、線の平滑化、部分消しゴム、ストローク消しゴム、投げ縄選択（移動・コピー・削除）、図形（直線・四角・楕円・三角・矢印）、テキスト、画像挿入（移動・拡大・回転・透明度）、レーザーポインター、元に戻す/やり直す、パームリジェクション、指=スクロール/ピンチ・ペン=描画の区別、ホバー表示
- **用紙**: 無地・横罫線・方眼・ドット・コーネル式・原稿用紙・英語罫線・五線譜・座標用紙・単語帳・学習計画表、罫線間隔・用紙色
- **原稿用紙**: 標準20マス×20行=400マス（1行マス数・総マス数変更可）、テキスト入力の自動配置（段落頭1マス空け・禁則処理・縦中横）と手書き入力の切替、ページまたぎ連続入力と自動ページ追加、文字数・残りマス数表示
- **PDF教材 + 余白追加（最大の特徴）**: 取り込み時に右側へ書き込み余白を自動追加。左右上下の幅を自由に変更（全ページ一括可）、余白の用紙選択可。元のPDFは非破壊、余白と注釈は別管理。教材と余白は一体でスクロール・拡大縮小、余白込みPDF書き出し・共有
- **ページ管理**: 追加・複製・削除・しおり、サムネイル
- **暗記カード**: 作成・編集・デッキ/教科、CSV/TSV取り込み、シャッフル、苦手優先、間隔反復（Leitner、復習日自動）、正解率、ノートから作成
- **赤シート**: 赤文字を隠し、タップで1つずつ表示
- **学習タイマー**: ポモドーロ / カウントダウン / ストップウォッチ、教科別記録、今日・今週・今月の集計とグラフ
- **その他**: ダークモード、スマホ/タブレット別UI、JSON書き出し、アプリ内ChatGPT（自分のアカウントでログイン、質問文コピー）

### 検証済み
- `flutter analyze`: エラー0
- `flutter test`: 12件合格（モデルJSON往復・余白計算・部分消去・投げ縄・筆圧・間隔反復・原子保存・ホーム表示・エディタ描画）

### 未検証 / 未実装（完成扱いにしていません）
- 実機（iPad + Apple Pencil / Android + S Pen）での遅延・筆圧、iOSビルド（macOS/Xcode必須、CI構成済み）
- 書類スキャン、手書き認識、PDF結合/分割/テキスト選択、図形の手書き自動認識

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
- Phase 2: 書類スキャン、PDF結合/分割、図形自動認識、検索強化
- Phase 3: カードの画像/音声、選択式・穴埋め、テスト管理・通知
- Phase 4: 同期（Supabase）、録音とノート同期
- Phase 5: 実機最適化、アイコン/チュートリアル、ストア公開準備
