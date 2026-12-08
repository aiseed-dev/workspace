# 作業台帳（runbook）— 運用の書き場所はここ一つ

「どうやるんだったか」と思ったら、まずこの表。詳細は右端のリンク先にある。
最速で引くには `python3 scripts/daicho.py`——この台帳を直接読むランチャー
（打って絞って Enter でコピー。写しは作らない、正はこのファイル）。
**道具や手順が増えたら、説明を増やす前にこの表へ行を足すこと。**

## 何をどこに置くか

| 中身 | 公開してよい | 内部の情報 |
|---|---|---|
| テキスト（文章・手順・設定・コード・.ics・CSV） | GitHub | Forgejo（`git.aiseed.dev`） |
| テキスト以外（docx・PDF・写真・大きなファイル） | web（サイトの一部なら Cloudflare Pages、それ以外は `files.aiseed.dev` の公開フォルダ） | SFTP の共有フォルダ |

できるだけテキスト（Markdown）で書く。外に出すときだけ AI に docx や PDF に変換させ、正本はテキストのまま git に置く。
個人情報と機密は GitHub に置かない（git の履歴からは消しにくく、GitHub は Microsoft のサービス）。

## 日常の作業

| やりたいこと | どこで | コマンド | 詳細 |
|---|---|---|---|
| サイトを更新する（aiseed.dev / timej.net） | 手元の PC | サイトのリポジトリで `python3 deploy.py` | [cloudflare-pages-migration.md](cloudflare-pages-migration.md) |
| 共有フォルダを使う | 手元の PC | `sftp://名前@files.aiseed.dev`（WinSCP / Cyberduck / ファイルマネージャー） | [debian-server-setup.md](debian-server-setup.md) 6 章 |
| 文書を編集する | 手元の PC | Euro-Office で開いて保存し、共有フォルダに戻す | — |
| 内部のテキストを共有する | 手元の PC | `git clone https://git.aiseed.dev/組織/リポジトリ.git`（パスワード欄にアクセストークン） | [debian-server-setup.md](debian-server-setup.md) 12 章 |
| 外の人にファイルを渡す | サーバー | 公開フォルダに推測できない名前のフォルダを作って置き、`https://files.aiseed.dev/<名前>/ファイル` を渡す | 同 8 章 |

## サーバーの運用（web と SFTP の台）

| やりたいこと | どこで | コマンド | 詳細 |
|---|---|---|---|
| 新しい台を立てる | サーバー | マニュアル通り | [debian-server-setup.md](debian-server-setup.md) |
| 利用者を足す | サーバー | `useradd -M -G sftpusers,部署 -s /usr/sbin/nologin 名前` → `passwd 名前` | 同 6 章 |
| ランダムなパスワードを作る | サーバー | `openssl rand -base64 18` | 同 6 章 |
| 利用者を止める | サーバー | `usermod -L 名前` | 同 6 章 |
| 部署を変える | サーバー | `gpasswd -a 名前 グループ`（外すときは `-d`） | 同 6 章 |
| フォルダにグループの権限を付ける | サーバー | `setfacl -m g:グループ:rwx フォルダ` と `setfacl -d -m g:グループ:rwx フォルダ`（閲覧だけなら `rx`） | 同 4 章 |
| 権限を見る | サーバー | `getfacl フォルダ` | 同 4 章 |
| 推測できないフォルダ名を作る | どこでも | `python3 -c "import secrets; print(secrets.token_urlsafe(16))"` | 同 8 章 |
| SFTP の閉じ込めが効いているか確かめる | サーバー | `sshd -T -C user=名前,host=x,addr=203.0.113.5` | 同 5 章 |
| sshd の設定を反映する | サーバー | `sshd -t && systemctl reload ssh` | 同 5 章 |
| 総当たりの状況を見る | サーバー | `fail2ban-client status sshd` | 同 9 章 |
| ACL マスクの働き手を見る | サーバー | `systemctl list-timers fix-acl-mask.timer` | 同 7 章 |
| バックアップ（自動・毎日 3:00） | サーバー | 手動は `/usr/local/sbin/backup-sftp /srv/sftp /srv/backups` | 同 10 章 |
| Forgejo を丸ごと保存する | サーバー | `forgejo dump`（DB とリポジトリを一つのファイルに） | 同 12 章 |
| バックアップから戻す（ACL ごと） | サーバー | `tar --acls --xattrs -xzf files-日付.tar.gz -C /srv` ※`--acls` を忘れるとグループの権限が全部消える | [scripts/backup.sh](../scripts/backup.sh) |

## 開発と道具

| やりたいこと | どこで | コマンド | 詳細 |
|---|---|---|---|
| Python プログラム一般の動かし方 | — | venv の三行の型 | [python-howto.md](python-howto.md) |
| 台帳ランチャー | 手元 | `python3 scripts/daicho.py`（この runbook を直接読む。写しの台帳は持たない） | [scripts/daicho.py](../scripts/daicho.py) |
| 棚卸し（何を管理しているかの一覧） | 手元/サーバー | `python3 scripts/tanaoroshi.py`（現実を走査して生成。手で書く台帳は持たない） | [scripts/tanaoroshi.py](../scripts/tanaoroshi.py) |
| 保管した蔵（kura）のテストを回す | 手元 | venv を作って `pip install -e '.[dev]'` → `pytest` | [README](../README.md) |

## 定期の手作業（カレンダーに繰り返し予定として登録する）

自動処理（cron・timer）は棚卸しが走査で拾うが、人の手の定期作業は
やり忘れても痕跡が残らない。だからここに書き、繰り返し予定で思い出させる。

| いつ | 何 | やり方 |
|---|---|---|
| 月一 | バックアップが実際にできているか見る | `ls -lh /srv/backups` で日付とサイズを確認 |
| 月一 | ディスク残量を見る | `df -h /srv` |
| 月一 | 別の場所への複製が動いているか見る | 複製先の日付を確認 |
| 月一 | 利用者の棚卸し（辞めた人・使っていない人を止める） | `getent group sftpusers` と `lastlog` |
| 半年 | **復元テスト**（テストしていないバックアップはバックアップではない） | 別ディレクトリに `tar --acls --xattrs -xzf` で展開し、`getfacl` でグループの権限を確認 |
| 半年 | 公開フォルダの棚卸し（もう渡さなくてよいものを消す） | `ls -lt /srv/sftp/公開` |
| 年一 | Cloudflare トークンの棚卸し・作り直し | ダッシュボード → API Tokens |
| 年一 | ドメイン更新と支払い手段の確認 | レジストラの自動更新と期限 |
| 年一 | 送信 IP がブロックリストに載っていないか | mxtoolbox 等で固定 IP を検索 |
| 年一 | 棚卸しを回して全体を見る | `python3 scripts/tanaoroshi.py` |

## 場所と値

| 何 | 値 |
|---|---|
| Cloudflare トークン | `~/.config/cloudflare/pages.env`（chmod 600） |
| Pages プロジェクト名 | `aiseed-dev` / `timej-net` |
| 共有サーバーの名前 | `files.aiseed.dev`（SFTP も web も同じ名前） |
| 内部の git | `https://git.aiseed.dev`（Forgejo、HTTPS のみ） |
| 共有ファイルの正 | `/srv/sftp`（権限は POSIX ACL） |
| 利用者とグループの正 | `/etc/passwd`・`/etc/group`（SFTP 利用者は `sftpusers`） |
| sshd の設定 | `/etc/ssh/sshd_config.d/50-sftp.conf` |
| 鍵で入る利用者の公開鍵 | `/etc/ssh/authorized_keys/名前` |
| バックアップ置き場 | `/srv/backups`（毎日 3:00 cron。accounts-*.tar.gz はパスワードのハッシュを含む） |

## 決めごと（探さなくていいようにする規約）

- **入口の名前は固定**：どのサイトリポジトリも、デプロイの入口は常に `deploy.py`。迷ったら `python3 deploy.py`
- **置き場所は固定**：手順書は `docs/`、道具は `scripts/`、秘密はホームの `~/.config/`（chmod 600。リポジトリ・公開ディレクトリに置かない）
- **DNS とポート**：`files` の A レコードは必ず灰色雲（DNS only。SSH は Cloudflare のプロキシを通らない）。公開ポートは 22（SFTP）と 80/443 のみ。管理者のシェルは LAN からのみ（sshd が拒否）。25 は出る方も止めてある
- **権限は ACL で決め、マスクは開けておく**：グループの上限は名前付きの ACL が決める。マスクは働き手が毎分戻す
- **計算の置き場所は三種類**：口（サーバー常駐）/ 働き手（サーバーのタイマー起動）/ 手元の道具（使うときだけ）。新しい仕組みを作るときは、まずどれかを決める
- **説明はモノに貼る**：リポジトリは README の一行目、systemd は `Description=`、cron はコメント行。一覧（棚卸し）は走査で生成する——手で書いた管理台帳は腐る
- **走査できるのは痕跡のあるものだけ**：人の手の定期作業は痕跡を残さない唯一の例外なので、「定期の手作業」の表に書き、カレンダーの繰り返し予定で思い出させる
- **設計の理由を探すとき**は [aiseed-workspace-spec.md](aiseed-workspace-spec.md)。冒頭に 2026-12 の決定、その後ろに保管した蔵の設計がある
