#!/bin/sh
# 共有フォルダの ACL マスクを戻す（systemd タイマーで毎分動かす働き手）。
#
# SFTP クライアントは手元のファイルの権限（例 644）を送ってくる。新しいファイルの
# ACL マスクはそのグループ欄（r）に絞られ、フォルダで「編集可」にしたグループも
# 読むだけになってしまう。ここでマスクを広げ、実際の上限は各グループの ACL に任せる。
# OpenSSH の sftp-server には作成時の権限を固定するオプションがないため、この形にした。
set -eu
ROOT="${1:-/srv/sftp}"
find "$ROOT" -mindepth 1 -type f ! -perm -g=rw -exec setfacl -m m::rw {} +
find "$ROOT" -mindepth 1 -type d ! -perm -g=rwx -exec setfacl -m m::rwx {} +
