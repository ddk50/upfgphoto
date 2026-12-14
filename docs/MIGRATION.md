# 本番切替手順書（旧 upfgphoto → uprun）

旧システム（`legacy` ブランチ・Rails 7 / SQLite）から新システムへの本番移行ランブック。
上から順に実行できる形でまとめる。設計背景は ADR を参照（特に ADR-020: 移行マッピング、
ADR-021: MySQL 統一、ADR-022: ゴミ箱）。

**未確定事項は `[ ]` チェックボックスと `TBD` で残してある。決まり次第埋めること。**

> **2026-12-05 本番切替を実施済み**（takaha.si 同居構成, ADR-028）。以下のチェックは実施結果。
> 本番の実体: `ubuntu@takaha.si:~/repos/uprun`（compose.production.yaml の `uprun_app` + `uprun_db`）。
> 前段は `~/repos/host` の https-portal（`uprun.upfg.net -> http://uprun_app:80`）。

---

## 0. 前提と現状

- 移行の実体は ETL（`backend/lib/etl/legacy_importer.rb`、`bin/rails etl:import`）。
  **wipe → 全再構築のべき等設計**なので、リハーサルは何度でもやり直せる
- development / staging でリハーサル済み: 件数突合 4/4 OK
  （users 128 / photos 26,684 / folders 204 / tags 557、DB 部 約8秒 + 画像 attach）
- 旧本番の入力物は2つ: `production.sqlite3`（旧DB）と `data/prod/`（写真原本 121GB）。
  いずれも gitignore 済みで**絶対にコミットしない**

## 1. 事前準備（切替日より前にいつでも可）

### 1.1 サーバ・インフラ

- [x] 本番サーバ確保 → 既設 VPS **takaha.si**（Ubuntu 22.04 / 3.8GB / 390GB）に同居（ADR-028）。ステージングの設置場所は引き続き未定
- [x] MySQL 8.4 → `compose.production.yaml` の `db` サービス（internal ネットワークのみ、資格情報は `db.envs`）。DB/ユーザは初回起動時に自動作成
- [x] 写真用ディスク → ルートディスク上の `~/repos/uprun/data/storage`（= コンテナ内 `/data/storage`）。ETL 後 133GB
- [x] ドメイン・TLS → `uprun.upfg.net`。証明書は https-portal（Let's Encrypt 自動更新）

### 1.2 Google OAuth（CLAUDE.md 残タスク1）

- [x] Cloud Console で OAuth クライアント作成（同意画面は「本番環境」で公開すること。テストのままだと登録ユーザしか入れない）
- [x] 承認済みリダイレクト URI に `https://uprun.upfg.net/auth/google_oauth2/callback` を登録
  （開発用は `http://localhost:5173/auth/google_oauth2/callback`。**:3000 ではない**点に注意）
- [x] `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` → サーバの `prod.envs`

### 1.3 環境変数一覧

| 変数 | 用途 | 既定値 |
|---|---|---|
| `RAILS_ENV` | `production` | — |
| `SECRET_KEY_BASE` | Rails セッション署名 | 必須 |
| `DB_HOST` / `DB_PORT` / `DB_USERNAME` / `DB_PASSWORD` | MySQL 接続 | 127.0.0.1 / 3306 / uprun / — |
| `DB_NAME` | DB 名 | `uprun_production` |
| `STORAGE_ROOT` | ActiveStorage の保存先（大容量ディスク） | `backend/storage` |
| `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` | Google OAuth | 必須 |
| `MAX_UPLOAD_MB` | 1枚あたりのアップロード上限 | 50 |
| `TRASH_RETENTION_DAYS` | ゴミ箱保持日数 | 30 |
| `STORAGE_QUOTA_BYTES` | アップロード画面のストレージ表示の上限 | 未設定 = 使用量 + `STORAGE_ROOT` のディスクの実際の空き |
| ETL 用: `LEGACY_DB` / `LEGACY_DATA` / `SKIP_FILES` / `FORCE` | §3 参照 | — |

### 1.4 アプリ配置（Docker、ADR-025）

配信構成は **Rails 単一コンテナ**（React ビルドはイメージに焼き込み、Thruster :80 で配信。
静的配信用 nginx は不要 — TLS 終端は手前の既設リバースプロキシ）。

- [x] リポジトリを本番サーバへ clone（`~/repos/uprun`）
- [x] `prod.envs` / `db.envs` / `.env`（`LEGACY_ROOT`）を作成（いずれも権限 600・gitignore）
- [x] 共有 docker ネットワーク `web_network`（既存）
- [x] ビルドと起動:
  ```bash
  docker compose -f compose.production.yaml up -d --build
  ```
  起動時に `db:prepare` が自動実行される（べき等）。ヘルスチェックは `/up`
- [x] https-portal の `DOMAINS` を `uprun.upfg.net -> http://uprun_app:80` に変更（旧 uprun_nginx 経由を廃止）
- [x] SPA 直リンク（`/folders/...`）・`/g/*` の OGP・`/api/v1/me` が返ることを確認
- [x] CSRF: `/api/v1` の書き込みは X-CSRF-Token ヘッダ検証（実装済み。フロントは api.ts の mutate() が自動付与）

### 1.5 切替前の判断事項

- [ ] **nickname 不整合5件の expires_at 手動判断**（ADR-020 実装記録・ETL レポート出力）:
  46malonu / celeron1ghz / c5vecco / MooncraftShiden / Akiba_univ
  — whitelist の expires_at が自動で引き継げないため、admin が個別に設定するか無期限のままにするか決める

## 2. 旧本番の凍結とデータ転送（切替当日）

1. 旧 upfgphoto を書き込み停止（メンテナンス表示 or プロセス停止）。
   **この時点以降の旧システムへのアップロードは移行されない**
2. 旧本番から取得:
   - `db/production.sqlite3`
   - `data/prod/`（写真原本。121GB — 事前に rsync しておき、当日は差分同期にすると停止時間が短い）
3. 新サーバの任意パス（例 `/srv/legacy/`) に配置

## 3. ETL 実行

入力物は旧 upfgphoto ディレクトリを `/legacy` に読み取り専用マウントして直接読む（`.env` の `LEGACY_ROOT`, ADR-028）。

```bash
# 本番実行は FORCE=1 が必須 (誤爆ガード)
docker compose -f compose.production.yaml run --rm \
  -e FORCE=1 \
  -e LEGACY_DB=/legacy/db/production.sqlite3 \
  -e LEGACY_DATA=/legacy/data/prod \
  app bin/rails etl:import
```

- べき等（wipe → 再構築）なので失敗したらやり直してよい
- 画像 attach が中断した場合は `etl:attach`（DB は wipe せず未添付分のみ再開）
- レポートが `tmp/etl_report.txt` に出る。**確認必須項目**:
  - [x] 件数突合 4/4 OK（photos 26,684 / users 128 / folders 204 / tags 557、所要 約30分）
  - [x] `photos_with_unknown_uploader` 0 / 欠損 0 / 孤児 .jpg 0
  - [ ] nickname 不整合5件 → §1.5 の判断を admin 画面で反映

## 4. 稼働設定

- [x] ゴミ箱の日次パージを ubuntu ユーザの crontab に登録（ADR-022。毎日 4:00 JST、結果は Discord に投稿）:
  ```cron
  0 4 * * * cd /home/ubuntu/repos/uprun && /usr/bin/docker compose -f compose.production.yaml exec -T app bin/rails trash:purge >> log/trash_purge.log 2>&1
  ```
- [x] コンテナは `restart: always`（compose）でプロセス管理
- [x] `RAILS_ENV=production` が確実に効いていることを確認（本番で `POST /dev/login` が 404）
  （dev ログインのバックドアは development 以外でルートごと 404 — spec で固定済みだが env 誤設定だけが破る）

## 5. 切替後の動作確認チェックリスト

- [ ] **最初の admin のブートストラップ**（切替直後は Google 連携済み admin が居ないため必須）:
  admin 本人が Google ログイン → pending が作られる → サーバで紐付け:
  ```bash
  cd ~/repos/uprun
  docker compose -f compose.production.yaml exec app bin/rails runner 'User.pending.each { |u| puts [u.id, u.email].join(" ") }'
  docker compose -f compose.production.yaml exec -e PENDING_ID=<上の id> -e TARGET_ID=1 app bin/rails admin:link_google
  ```
- [ ] Google ログイン一巡: 新規 Google アカウント → pending → admin が紐付け or 承認
- [ ] 既存メンバーの紐付けフロー（ADR-020: 本人から旧 nickname を申告してもらい admin 画面で紐付け）
- [ ] フォルダ閲覧・サムネイル表示（遅延生成なので初回は生成が走る）
- [ ] 検索・タグサジェスト
- [ ] アップロード（形式検証・自動振り分け）
- [ ] 削除 → ゴミ箱 → 復元
- [ ] 共有リンク: 閲覧・ゲストアップロード・**Discord に貼って OGP カード展開**
- [ ] restricted フォルダが非メンバーに見えないこと（ADR-019）
- [ ] ログアウト
- [ ] admin: ユーザ管理・Ban・期限設定

## 5.5 日常のデプロイ（切替後）

**毎日 04:30 JST に定期デプロイ**される（`.github/workflows/deploy.yml`）。前回デプロイ以降に「CI を通過したコミット」が
master に入っていれば、SSH でサーバの **`~/repos/uprun/bin/deploy`**（そのコミットまで fast-forward → build → up →
healthy 待ち → https-portal reload → 疎通確認）を実行し、成否を Discord Webhook に投稿する。

- 変更が無い日は何もしない（通知もしない）。master の最新 CI が失敗していればデプロイを見送り、その旨を通知する
- 急ぐときは GitHub の Actions → Deploy → Run workflow（`force` で変更なしでも出し直し）。サーバで `bin/deploy` を直接実行してもよい
- 本番で動いているコミットはサーバの `~/repos/uprun/.deployed-revision`（bin/deploy が成功時に記録）
- デプロイ鍵: GitHub Secrets `DEPLOY_SSH_KEY`（秘密鍵）/ `DEPLOY_KNOWN_HOSTS`（ed25519 host key `SHA256:B518PYdu…`）/ `DISCORD_WEBHOOK_URL`。
  サーバの `~/.ssh/authorized_keys` で `command="/home/ubuntu/repos/uprun/bin/deploy",no-port-forwarding,no-pty,...` に固定済み
  （bin/deploy だけが動き、受け付けるのは `status` と `deploy <40桁sha>` のみ。シェル・ポート転送は不可）。鍵を無効化するときはその行（コメント `uprun-github-actions-deploy`）を消す

- `docker compose ... up -d --build` を直接叩かないこと。コンテナを作り直すと IP が変わるが、https-portal の nginx は
  起動時に解決した IP を使い続けるため **uprun だけ 502 になる**（2026-12-05 に実際に発生）。応急処置は
  `docker exec host-https-portal-1 nginx -s reload`（reload なので他ドメインは止まらない）
- takahashi（takaha.si / thethirdofmay.jp）にも同じ `bin/deploy` がある

## 5.6 本番のログを見る

app コンテナ（Thruster のリクエスト JSON と Rails のログ）はホストの **journald** に出している（`compose.production.yaml` の `logging`）。
デプロイでコンテナを作り直しても消えず、容量はホストの journald の上限（現状 4G）で古いものから消える。ubuntu は `adm` グループなので sudo 不要。

```bash
journalctl -t uprun_app -f                              # 追いかける
journalctl -t uprun_app --since "1 hour ago" --no-pager # 直近 1 時間 (--since "2026-12-06 00:00" も可)
journalctl -t uprun_app --since today -o cat | grep -v '"path":"/up"'   # 本文だけ・ヘルスチェック除外
journalctl -t uprun_app --since today -o cat | grep '"status":5'        # 500 系
```

- 1 リクエストを追うときは `request_id` で grep する（Thruster の JSON と Rails の `[request_id]` の両方に出る）
- `docker logs uprun_app` も使えるが、今のコンテナの分だけ（デプロイ前の分は journalctl で見る）
- MySQL（`uprun_db`）は Docker 既定の json-file のまま（変えると DB コンテナの作り直しになるため）

## 6. 公開とロールバック

- 公開 = https-portal の `DOMAINS` を `uprun_app` に向けて再作成（DNS は旧来どおり takaha.si を指しており変更不要）
- **ロールバック**: 旧システムへの切り戻しは**不可**（2026-12-05 に全数検査のうえ旧 `data/prod` と旧コンテナ・イメージを削除済み）。
  旧写真は NAS の `/uprun_backup/legacy-upfgphoto-backup.tar.gz` にのみ残る（下記）。新 uprun 側の障害は §7 の定期バックアップから復元する
- **バックアップ**: 旧本番の `data/`（135GB）・`db/`・各 compose / 設定は 2026-12-05 時点で手元 PC の `D:\uprun_backup` に取得し、
  2026-12-07 に tar.gz 1 本にまとめて NAS の `/uprun_backup/legacy-upfgphoto-backup.tar.gz`（143,104,991,247 バイト、
  sha256 `762e9bdc35fb97d422a4ff4fcf4bf11a33c5d78543a23854d43766a82f97daaa`、展開すると `uprun_backup/{configs,data,db}`）へ移した。
  D: 側は NAS のスナップショットに入ったのを確認して 2026-12-08 に削除済み
- [x] 旧 `~/repos/upfgphoto/data/prod`（135GB）と旧 uprun コンテナ・イメージを削除（2026-12-05。事前に ActiveStorage 27,599 件をチェックサムで全数検査し全一致。空き 61GB → 196GB）
- [x] 定期バックアップ（DB と写真実体を毎日自宅の NAS へ。2026-12-06, ADR-029 / §7）

## 7. バックアップと復元（ADR-029）

**毎日 04:10 JST**、自宅の dev.tertes.net（`kazushi`）の cron が `bin/backup-pull` を実行し、本番から次を取ってくる。
保存先 `/uprun_backup` は NAS（CIFS）で、**NAS が毎朝 05:00 JST に btrfs スナップショット**を取って世代になる。

| 保存先 | 中身 |
|---|---|
| `/uprun_backup/db/uprun_production.sql.gz` | DB 全体の mysqldump（毎回上書き） |
| `/uprun_backup/storage/` | 写真実体 `data/storage`（variant 込み。`--delete` しないので本番で消えたファイルも残る） |
| `/uprun_backup/LAST_SUCCESS` | 最後に最後まで成功した日時 |
| `/uprun_backup/legacy-upfgphoto-backup.tar.gz` | 旧 upfgphoto の控え（切替時点・固定。§6 参照。定期バックアップは触らない） |

- dev 側: スクリプトは `~/bin/uprun-backup`（リポジトリの `bin/backup-pull` のコピー。変えたら置き直す）、ログは `~/uprun-backup.log`。
  鍵は `~/.ssh/uprun_backup_ed25519`。`~/.config/uprun-backup/discord_webhook` に Webhook URL を置けば成否を Discord に投稿する
- 本番側: `~/.ssh/authorized_keys` でその鍵を `command="/home/ubuntu/repos/uprun/bin/backup-serve",restrict` に固定済み
  （受け付けるのは `dump` と読み取り専用の rsync だけ）。無効化するときはその行（コメント `uprun-backup-pull`）を消す
- 前回の実行が終わっていなければ（初回の全量転送など）次の回はスキップする
- 帯域を絞るときは `UPRUN_BACKUP_BWLIMIT=2m ~/bin/uprun-backup`（rsync の `--bwlimit`。初回の全量転送は 2MB/s で実施）

### 復元

1. NAS のスナップショット（`snaps-uprun/uprun_backup.<日時>`）から戻したい日の `db/` と `storage/` を選ぶ。
   **同じスナップショットの DB と storage を組で使う**（DB が参照する写真は必ずその storage にある）
2. 写真: `storage/` の中身を本番の `~/repos/uprun/data/storage/` へ rsync で戻す（余分なファイルがあっても害はない）
3. DB: app を止めてから流し込む（`db.envs` の root パスワードは DB コンテナ内の環境変数で使う）
   ```bash
   docker compose -f compose.production.yaml stop app
   gunzip -c uprun_production.sql.gz | docker exec -i uprun_db sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot "$MYSQL_DATABASE"'
   ~/repos/uprun/bin/deploy --no-pull   # app を作り直して https-portal を reload
   ```
