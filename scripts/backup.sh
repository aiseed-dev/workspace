#!/bin/sh
# 共有サーバーのバックアップ。要点は二つ。
# 1. 権限は POSIX ACL にある。--acls を付けないと、戻したときにグループの権限が全部消える
# 2. 利用者とグループは OS のアカウント。/etc の該当ファイルも一緒に取らないと、
#    戻した先で ACL が指すグループが存在しない
set -eu

SRC="${1:?使い方: backup.sh 共有ルート 保存先   例: backup.sh /srv/sftp /srv/backups}"
DEST="${2:?使い方: backup.sh 共有ルート 保存先}"

STAMP=$(date +%Y%m%d-%H%M%S)
mkdir -p "$DEST"

tar --acls --xattrs -czf "$DEST/files-$STAMP.tar.gz" \
    -C "$(dirname "$SRC")" "$(basename "$SRC")"
tar -czf "$DEST/accounts-$STAMP.tar.gz" -C / \
    etc/passwd etc/group etc/shadow etc/gshadow etc/ssh/sshd_config.d \
    $( [ -d /etc/ssh/authorized_keys ] && echo etc/ssh/authorized_keys )
chmod 600 "$DEST/accounts-$STAMP.tar.gz"

echo "保存した:"
echo "  $DEST/files-$STAMP.tar.gz"
echo "  $DEST/accounts-$STAMP.tar.gz（パスワードのハッシュを含む。600 で保管）"
echo "復元（ACL ごと）: tar --acls --xattrs -xzf files-$STAMP.tar.gz -C $(dirname "$SRC")"
