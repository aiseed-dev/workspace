# Debian サーバー構築マニュアル — web と SFTP の共有サーバー

Ubuntu 24.04 のサーバーを Debian にクリーンインストールし、ファイル共有の台として立てる手順。
静的サイト（aiseed.dev / timej.net）は先に Cloudflare Pages へ移してあること
（[cloudflare-pages-migration.md](cloudflare-pages-migration.md)）。

> 2026-12 の決定：自前の Workspace 実装（蔵 / kura）は保管し、この台は
> **OpenSSH（SFTP）と web サーバーだけ**で運用する。自分で書くコードはない。
> 理由は spec 冒頭の「2026-12 の決定」を参照。

## 決定済みの構成

- **利用者 = OS のアカウント**。SFTP 専用（シェルなし）で、`/srv/sftp` に閉じ込める
- **権限 = Linux のグループ + POSIX ACL**。一つのフォルダに複数のグループを付けられ
  （例：営業は閲覧、総務は編集）、新しく作られたファイルにも引き継がれる
- **編集は各自の PC**（Euro-Office など）。サーバーはファイルを預かるだけ
- **外の人への受け渡しとカレンダー購読 = web**。公開フォルダの中に推測できない名前の
  フォルダを作り、その URL を渡す
- 外に開けるのは **22（SFTP）と 80/443（web）だけ**。管理者のシェルは LAN からのみ
  （sshd 自身が外からの管理者ログインを拒否する）
- 25 番は出る方も止める（固定 IP のメール送信の評判を守るため）

```
インターネット ──22───▶ sshd ─┬─ sftpusers：SFTP のみ・/srv/sftp に閉じ込め・シェルなし
                               └─ 管理者：LAN からのみ（外からは sshd が拒否）
               ──443──▶ Caddy / nginx ──▶ /srv/sftp/公開（名前を知っている URL だけ取れる）
データ：/srv/sftp（権限は POSIX ACL）／利用者とグループ：/etc/passwd・/etc/group
```

> 検証：この手順の sshd 設定・ACL・マスク修正・バックアップは、OpenSSH 9.6 の環境で
> 実際に利用者を作ってログインし、確かめてある。Debian 13 の OpenSSH は 10.x なので、
> 手順 5 と確認リストのコマンドを実機で必ず実行すること。

---

## 1. インストール前に（旧サーバーで）

```sh
ls /var/www /home /etc/nginx/sites-enabled   # 残っている自分のデータを確認
# 必要なものを手元か別ディスクに rsync しておく
```

## 2. Debian のインストール

- Debian 安定版の netinst イメージで通常インストール。パーティションはガイド付き・ext4 のままでよい
  （ext4 は POSIX ACL に標準で対応している）
- ソフトウェア選択は「SSH サーバー」と「標準システムユーティリティ」だけ
- 管理者アカウントには鍵でログインできるようにしておく（パスワード認証は手順 5 で切る）

## 3. 基礎固め（root で）

```sh
apt update && apt install -y acl fail2ban rsync curl ufw unattended-upgrades
apt install -y caddy                                 # web は A. Caddy か
apt install -y nginx certbot python3-certbot-nginx   #       B. nginx のどちらか一方

ufw allow 22/tcp          # SFTP（外部の利用者も使う）
ufw allow 80,443/tcp      # web
ufw deny out 25/tcp       # 乗っ取られてもスパムを直接送れないように
ufw enable

dpkg-reconfigure -plow unattended-upgrades   # 自動セキュリティ更新
```

## 4. 共有フォルダの骨組み

```sh
groupadd sftpusers                      # SFTP 利用者は全員このグループ
mkdir -p /srv/sftp/共有 /srv/sftp/公開
chown root:root /srv/sftp /srv/sftp/共有 /srv/sftp/公開
chmod 755 /srv/sftp                     # 閉じ込めの根：root 所有・他人が書けないこと（sshd の要件）
chmod 750 /srv/sftp/共有 /srv/sftp/公開
setfacl -m g:sftpusers:rx /srv/sftp/共有   # 全員が「共有」の中の名前を見られる
```

部署ごとのフォルダと権限（例：規程フォルダ。営業は閲覧、総務は編集）：

```sh
groupadd eigyo; groupadd soumu
mkdir /srv/sftp/共有/規程 && chown root:root /srv/sftp/共有/規程 && chmod 750 /srv/sftp/共有/規程
setfacl    -m g:eigyo:rx,g:soumu:rwx /srv/sftp/共有/規程   # いまある中身への権限
setfacl -d -m g:eigyo:rx,g:soumu:rwx /srv/sftp/共有/規程   # 新しく作られる中身にも引き継ぐ
getfacl /srv/sftp/共有/規程                                 # 確認
```

注意：読めるフォルダの中にある**サブフォルダの名前は、中に入れない人にも見える**。
名前自体を隠したいフォルダは、そのグループしか読めない親フォルダの下に置く。

## 5. sshd の設定（SFTP 専用・閉じ込め・管理者は LAN のみ）

`/etc/ssh/sshd_config.d/50-sftp.conf`（LAN の範囲 `192.168.1.0/24` は自分の環境に読み替え）：

```
AuthorizedKeysFile /etc/ssh/authorized_keys/%u .ssh/authorized_keys
# 既定：鍵認証のみ・root ログイン禁止
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no

# 外部の利用者：SFTP 専用・/srv/sftp に閉じ込め・シェルなし
Match Group sftpusers
    ChrootDirectory /srv/sftp
    ForceCommand internal-sftp -u 0002
    PasswordAuthentication yes
    AllowTcpForwarding no
    AllowAgentForwarding no
    X11Forwarding no
    PermitTunnel no

# それ以外（管理者）は LAN の外からは入れない
Match Group *,!sftpusers Address *,!192.168.1.0/24,!127.0.0.1
    DenyUsers *
```

```sh
mkdir -p /etc/ssh/authorized_keys
sshd -t && systemctl reload ssh

# 効き方を sshd 自身に評価させて確かめる（実機で必ずやる）
sshd -T -C user=利用者名,host=x,addr=203.0.113.5 | grep -E "^(chrootdirectory|forcecommand)"
#   → chrootdirectory /srv/sftp / forcecommand internal-sftp -u 0002 と出ること
sshd -T -C user=管理者名,host=x,addr=203.0.113.5 | grep denyusers
#   → denyusers * と出ること（外からの管理者ログインは拒否）
```

ルーターで 22 をこのサーバーへ転送する（ログの雑音を減らしたければ、外側は 2222 などの
別番号から内側の 22 へ転送してもよい。安全性は変わらない）。

## 6. 利用者を足す

```sh
useradd -M -G sftpusers,soumu -s /usr/sbin/nologin 名前   # ホームは作らない・シェルなし
openssl rand -base64 18                                  # 長いランダムなパスワードを作る
passwd 名前                                              # それを設定して本人に渡す
```

鍵で入ってもらう場合は、本人の公開鍵を `/etc/ssh/authorized_keys/名前` に置く（644）。
外す：`usermod -L 名前`（停止）／`userdel 名前`（削除）。部署を変える：`gpasswd -a/-d 名前 グループ`。

利用者に渡すもの：サーバー名（例 `files.aiseed.dev`）、ポート、名前、パスワード。
クライアントは Windows なら WinSCP、Mac なら Cyberduck、Linux はファイルマネージャーに
`sftp://名前@files.aiseed.dev` と打つだけでよい。

## 7. ACL マスクを直す働き手（必須）

SFTP クライアントは手元のファイルの権限（例 644）を送ってくる。すると新しいファイルの
ACL マスクが「読むだけ」に絞られ、**編集可にしたグループの同僚もそのファイルを直せなくなる**
（実際に試して確認した落とし穴。OpenSSH には作成時の権限を固定する設定がない）。
毎分マスクを戻す働き手を置く：

```sh
install -m 755 scripts/fix-acl-mask.sh /usr/local/sbin/fix-acl-mask
```

`/etc/systemd/system/fix-acl-mask.service`：

```ini
[Unit]
Description=共有フォルダの ACL マスクを戻す（SFTP アップロード後の編集権限の回復）

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/fix-acl-mask /srv/sftp
```

`/etc/systemd/system/fix-acl-mask.timer`：

```ini
[Unit]
Description=fix-acl-mask を毎分動かす

[Timer]
OnCalendar=minutely

[Install]
WantedBy=timers.target
```

```sh
systemctl daemon-reload && systemctl enable --now fix-acl-mask.timer
```

アップロード直後の最大 1 分だけ、同僚が上書きできない時間がある。権限の上限は各グループの
ACL が決めるので、マスクは常に開けておくのがこの構成の決まり。

## 8. web：公開フォルダとカレンダー

DNS：Cloudflare に A レコード `files`（サーバーのグローバル IP）を **DNS only（灰色雲）**で作る。
SFTP も同じ名前で使える（Cloudflare のプロキシは SSH を通さないので、灰色でなければならない）。

web サーバー（Caddy なら `caddy`、nginx なら `www-data`）には公開フォルダだけを読ませ、
SFTP 利用者はそこへ置けるようにする：

```sh
setfacl -R -m u:caddy:rx,g:sftpusers:rwx /srv/sftp/公開
find /srv/sftp/公開 -type d -exec setfacl -d -m u:caddy:rx,g:sftpusers:rwx {} +
# 確かめる：web サーバーは公開フォルダは読めて、共有フォルダは読めないこと
su -s /bin/sh caddy -c 'ls /srv/sftp/公開 && ls /srv/sftp/共有'   # 後者は Permission denied
```

**A. Caddy** `/etc/caddy/Caddyfile`：

```
files.aiseed.dev {
    root * /srv/sftp/公開
    file_server            # browse は付けない：一覧は出さず、名前を知っている人だけ取れる
}
```

**B. nginx** `/etc/nginx/sites-available/files.aiseed.dev`（`autoindex` は既定で off のまま）：

```nginx
server {
    listen 80;
    server_name files.aiseed.dev;
    root /srv/sftp/公開;
}
```

```sh
ln -s /etc/nginx/sites-available/files.aiseed.dev /etc/nginx/sites-enabled/
nginx -t && systemctl reload nginx && certbot --nginx -d files.aiseed.dev
```

外の人に渡す：公開フォルダの中に推測できない名前のフォルダを作り、そこに置いて URL を渡す。

```sh
python3 -c "import secrets; print(secrets.token_urlsafe(16))"   # フォルダ名を作る
# 渡す URL：https://files.aiseed.dev/<その名前>/資料.pdf
```

取り消すときはフォルダを消すか名前を変える（期限付きのリンクはない）。

カレンダー：`.ics` ファイルを同じように公開フォルダの中に置けば、その URL を Google カレンダーや
iPhone のカレンダーで「URL で購読」できる。`.ics` は Thunderbird などのカレンダーアプリで
書き出すか、文章からローカル AI に下書きさせる。

## 9. fail2ban（パスワードの総当たり対策）

Debian の fail2ban は sshd の監視が最初から有効。動いていることを確かめる：

```sh
fail2ban-client status sshd     # 監視中で、Banned IP が数えられていること
```

## 10. バックアップ（毎日）

権限は ACL に、利用者とグループは /etc にある。**両方を取らないと戻せない**。

```sh
install -m 755 scripts/backup.sh /usr/local/sbin/backup-sftp
mkdir -p /srv/backups && chmod 700 /srv/backups
crontab -e
# 共有ファイル（ACL 込み）と利用者アカウントを毎日 3:00 に保存
0 3 * * * /usr/local/sbin/backup-sftp /srv/sftp /srv/backups
```

戻すとき：`tar --acls --xattrs -xzf files-日付.tar.gz -C /srv`。**`--acls` を付けずに戻すと
グループの権限が全部消える**（確認済み）。別のマシンへ戻すときは、先に同じ名前のグループと
利用者を作っておく（accounts-日付.tar.gz に入っている）。/srv/backups は別の場所にも写すこと。

## 11. セキュリティ

### 開けている口の評価

| 口 | 評価 |
|---|---|
| sshd（22） | 総当たりは開けた日から毎日来る。外部の利用者はパスワード可だが、長いランダムなものを管理者が発行し fail2ban で抑える。鍵にすれば総当たりの心配はなくなる。**一番怖いのは設定の間違いでシェルを渡すこと**——手順 5 の `sshd -T -C` で、SFTP 専用・閉じ込めが効いていることを必ず確かめる |
| web（80/443） | 公開フォルダを静的に配るだけ。自作のコードがないので、壊れる部分は Caddy / nginx だけ。一覧を出さない設定が要（名前を知らない人は取れない） |
| 管理者のシェル | 外からは sshd が拒否する。外から管理したくなったら、自分専用の WireGuard / Tailscale を入れる |

SFTP 利用者はシェルを持たないので、アカウントを乗っ取られても、できるのはその人の権限内の
ファイルの読み書きだけ。サーバーからメールを送ることはできない。

### メール IP（固定 IP の送信の評判）の保全

この固定 IP はメール送信にも使っている。乗っ取られてスパム送信に使われると、IP が
ブロックリストに載り、回復に長い時間がかかる。だから：

- アウトバウンド 25 を塞ぐ（手順 3）。25 のインバウンドはルーターで転送しない
- ドメイン側で SPF を正規の送信経路だけに絞り、DKIM 署名、DMARC を設定する

### メール受信

この台では受信しない。受信は さくらのメールボックス に任せている（25 番の公開と MTA の運用は
攻撃面の質が違うため）。

## 12. Forgejo：内部のテキストを git で

内部情報のテキスト（手順・議事録・設定・Markdown の文書）は、自前の git サーバー Forgejo に置く。
公開してよいテキストは GitHub、テキストにできないファイルは SFTP か web（runbook の「置き場所」）。

**HTTPS だけで動かし、SSH は使わない。** Forgejo の git ユーザーは sftpusers ではないので、
SSH で使うと手順 5 の「LAN の外からは拒否」に引っかかる。HTTPS だけなら開ける口は 443 のまま
増えず、sshd の設定も変えずに済む。

> 未検証：この手順を書いた環境からは配布元（codeberg.org）に届かず、インストールは試していない。
> インストール手順と systemd の設定は [Forgejo の公式手順](https://forgejo.org/docs/latest/admin/installation/)
> に従い、下の設定値と確認リストで仕上げること。

1. DNS：Cloudflare に A レコード `git`（サーバーのグローバル IP）を **DNS only（灰色雲）**で作る
2. 公式手順で Forgejo を入れる（バイナリは版を固定。データは `/var/lib/forgejo`、DB は SQLite で足りる）
3. `/etc/forgejo/app.ini` の要点：

```ini
[server]
DOMAIN      = git.aiseed.dev
ROOT_URL    = https://git.aiseed.dev/
HTTP_ADDR   = 127.0.0.1      ; 外からはリバースプロキシ経由だけ
HTTP_PORT   = 3000
DISABLE_SSH = true           ; HTTPS だけで使う

[service]
DISABLE_REGISTRATION = true  ; 利用者は管理者が作る

[database]
DB_TYPE = sqlite3
```

4. リバースプロキシ（Caddy の例。nginx なら手順 8 と同じ形で `client_max_body_size` を広げる）：

```
git.aiseed.dev {
    reverse_proxy 127.0.0.1:3000
}
```

5. 利用者は管理者が web の管理画面で作る。git の clone / push は、各自が Forgejo の設定画面で
   作るアクセストークンをパスワード欄に入れて使う（`https://git.aiseed.dev/組織/リポジトリ.git`）
6. バックアップ：`forgejo dump` が DB とリポジトリを一つのファイルにまとめる。手順 10 の cron に足し、
   `/srv/backups` に書き出す

## 確認リスト

- [ ] `sshd -T -C` で、利用者は SFTP 専用・閉じ込め、管理者は外から拒否になっている（手順 5）
- [ ] 外部の回線から SFTP でログインでき、`/共有` 以外（例 `/etc`）は見えない
- [ ] 外部の回線から `ssh 利用者名@files.aiseed.dev` が「This service allows sftp connections only.」で拒否される
- [ ] 外部の回線から管理者でログインできない
- [ ] 編集可のグループの人がアップロードしたファイルを、同じグループの別の人が 1 分後に上書きできる（手順 7）
- [ ] 閲覧のみのグループの人は、読めるが上書きできない
- [ ] `https://files.aiseed.dev/` で一覧が出ない（403 か 404）。名前を知っている URL は取れる
- [ ] `fail2ban-client status sshd` が動いている
- [ ] バックアップを別ディレクトリに戻して、`getfacl` でグループの権限が残っている
- [ ] アウトバウンド 25 が塞がっている（`nc -w3 gmail-smtp-in.l.google.com 25` が失敗する）
- [ ] `https://git.aiseed.dev/` に外からつながり、管理者以外は登録できない
- [ ] Forgejo の 3000 番が外から直接見えない（`curl http://公開IP:3000` が届かない）
- [ ] アクセストークンで clone と push ができる
- [ ] 再起動後に sshd・web・Forgejo・fix-acl-mask.timer が自動で上がる
