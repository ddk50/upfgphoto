# uprun プロジェクトガイド

写真共有サービス upfgphoto のフルリプレイス（モノレポ）。旧システムは `legacy` ブランチに凍結済み。

## 現在地（2026-12-05 時点）

**本番稼働中**: 2026-12-05 に旧 upfgphoto から切替済み。`https://uprun.upfg.net`

- 本番の実体は既設 VPS **takaha.si**（`ssh ubuntu@takaha.si`、`~/repos/uprun`）。`compose.production.yaml` の `uprun_app`（Rails, Thruster→Puma）+ `uprun_db`（MySQL 8.4）。前段は `~/repos/host` の https-portal が直結（ADR-025 / ADR-028）
- 同じ VPS に takaha.si / thethirdofmay.jp（`~/repos/takahashi`）と comiket 系が同居している。**https-portal の再作成は全ドメインが一瞬止まる**ので注意
- ETL 本番実行済み（写真 26,684 枚 / 欠損 0 / 件数突合 4/4 OK）。**デプロイは毎日 04:30 JST に自動**: `.github/workflows/deploy.yml` が、前回デプロイ以降に CI 通過済みのコミットが master に入っていればサーバの `bin/deploy` を実行し、結果を Discord に投稿する（変更なしの日は何もしない。急ぐときは Actions の Deploy を手動実行）。手動で出すときもサーバ上で `~/repos/uprun/bin/deploy`（compose で直接作り直すと、https-portal が旧コンテナの IP を掴んだまま 502 になる）
- ゴミ箱の日次パージは ubuntu の crontab（4:00 JST）、結果は Discord Webhook に投稿（ADR-022 追補）
- バックアップは自宅の dev.tertes.net が毎日 04:10 JST に pull（`bin/backup-pull` → `bin/backup-serve`）。保存先 `/uprun_backup` は NAS で、世代は NAS の btrfs スナップショット（05:00 JST）。手順・復元は `docs/MIGRATION.md` §7（ADR-029）
- 運用手順は `docs/MIGRATION.md`。旧システムへの切り戻しは不可（旧データ・旧コンテナは削除済み。旧写真の控えは NAS の `/uprun_backup/legacy-upfgphoto-backup.tar.gz` のみ。`docs/MIGRATION.md` §6）

**残タスク**:
1. 最初の admin の Google 紐付け（`docs/MIGRATION.md` §5 のブートストラップ手順）と切替後の動作確認チェックリスト
2. ETL レポートの nickname 不整合5件 (46malonu, celeron1ghz, c5vecco, MooncraftShiden, Akiba_univ) の expires_at 手動判断
3. ステージングのサーバ設置場所は未定 (構成コードは staging 環境として準備済み)

**本番切替後に回すと決めたもの**:
- **フォルダの階層移動**（`/a/b/c` → `/x/y/c`）。リネーム（ADR-023, `FolderRenamer`）は実装済みだが移動は意図的にスコープ外。機構は同じ「folder_path 接頭辞の前置換」で済む一方、権限設計が別物なので実装時は以下に注意:
  - 移動は**アクセス制御の継承コンテキストが変わる**（リネームは変わらない）。持ち出し方向の漏洩は移動元の `can_edit_access?`（ADR-019 隷属）が自動で防ぐが、**持ち込み方向**（自分のフォルダを他人の restricted 配下へ）は隷属に入る旨の確認 UI を出すこと
  - 移動先の親にも編集権を要求する（対称性）。**自己子孫への移動（循環）の禁止**は新規バリデーションが必要
  - 移動先の未実体化中間パスは移動者を first-creator 登録（`register_first_creator!` と同じ扱い）。同名衝突は 409 で拒否（リネームと同じ）
  - 決定時は次の空き番号の ADR として記録し（ADR-024 は型検査、ADR-029 はバックアップで使用済み）、`folder_renamer_spec` のスナップショット突合ヘルパー（`spec/support/snapshot_helpers.rb`）でホワイトボックス検証を書くこと

**ローカル開発の起動**: README.md 参照。dev ログインは画面の「開発用ログイン」に user id (1=admin tatarou1986)。MySQL は `backend/compose.yaml` (docker)。旧DB/写真原本は `~/repos/upfgphoto` (legacy ブランチ・凍結)。

## 最重要ドキュメント

- **`docs/ADR.md`** — 全設計判断。仕様の疑問はまずここを見る。新しい設計判断も必ずここに追記する
- **`docs/MIGRATION.md`** — 本番切替手順書（ランブック）。残タスクの実施状況・未確定事項（TBD）もここに反映する
- `frontend/src/lib/access.test.ts` — アクセス制御（ADR-019 無条件隷属ルール）の実行可能な仕様書。backend 実装時は RSpec に移植する

## 設計の柱（詳細は ADR）

- フォルダは実体を持たず、写真の path 文字列から導出される仮想概念（ADR-003）。空フォルダは存在しない（ADR-014）
- タグは内部実装。一般 UI は「キーワード」と横断検索バーで吸収（ADR-004）
- 3ロール: admin / user / guest。アクセス制御はフォルダ単位・親→子継承（ADR-005, 006）
- オーナー = パスを最初に実体化した人。公開設定は他人の restricted に無条件隷属（ADR-019）
- 共有リンクは 22文字 base62 トークン、発行・停止は台帳記録（ADR-008, 018）
- 認証: Google OAuth のみ（uid = OIDC `sub`）。旧 Twitter UID は identities テーブルで併存（ADR-020 / 移行プラン）

## リポジトリ運用

- このリポジトリは旧 upfgphoto と同一（git worktree）。`~/repos/upfgphoto` は `legacy` ブランチのまま凍結し、旧本番の参照・ETL 入力元（`db/production.sqlite3`・`data/prod/`、いずれも gitignore 済み）として使う
- **`*.sqlite3` と `data/` は絶対にコミットしない**（実ユーザの個人データ）

## 規約

- 新規フロントエンドコードは TypeScript 必須
- frontend: `npm run lint`・`npm run build`（tsc 込み）・`npm test` を通してから完了とする（3つとも CI で実行）
- 大きめの実装は方向性をすり合わせてから着手（ユーザの明示的な好み）
- テストの describe/it には対応する ADR 番号を明記する（例: `(ADR-019)`）。対応 ADR が無い・番号が曖昧な場合は付けない（誤付与より無記載）
