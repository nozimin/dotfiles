# Dockerの点検・整理

- `DOCKER_HOST` や `DOCKER_CONTEXT` が設定されていたら診断を停止する。`docker context show` と contextの接続先を確認し、対象のMacのDocker Desktopソケットを特定する。デーモンに接続する各コマンドには `docker --host <確認済みのソケットURL>` を使う。削除の直前にも接続先を再確認する。
- `docker system df -v`、`docker ps -a`、`docker image ls`、`docker volume ls --filter dangling=true` を確認する。停止コンテナもイメージ・ボリュームを参照する。必要に応じCompose projectラベルとmount情報を個別に確認する。`docker inspect` 全量やEnvは出力しない。
- コンテナ: 通常の開発環境は維持。古いPR検証・一時環境をプロジェクト単位で提示し、承認された停止コンテナだけ `docker rm ID...` で削除する。`-v` や `-f` を付けない。
- イメージ: コンテナ削除後に再評価する。参照されないイメージでも現行開発用や再取得不能なローカルビルドは維持する。タグ、再ビルド・pull可否、レジストリ認証、再取得時のバージョン差を確認する。対象を明示した `docker image rm IMAGE...` を優先し、包括的なpruneは別途承認する。`docker image prune -a` を既定の手順にしない。
- ビルドキャッシュ: 破棄後の再ビルド時間とネットワーク依存を説明し、承認後のみ `docker builder prune` 等を実行する。`-a` は別承認。キャッシュ量と実際の解放量を区別する。
- ボリューム: danglingはコンテナ未参照という意味であり不要ではない。ハッシュ形式の名前でも空とは限らない。DB・Redis・MinIO・名前付きボリューム・内容不明なボリュームは既定で維持。容量、由来、用途、データ復元可否を確認し、ユーザーがデータ不要と明示した個別名だけ `docker volume rm NAME...` で削除する。削除直前に参照がないことを再確認する。必要な場合は先にバックアップを提案する。名前パターンだけの一括削除は禁止。
- `docker system prune -a --volumes`、`docker volume prune -a`、強制削除、Docker DesktopのFactory Resetは通常の整理手順では実行しない。
- 各段階の後に `docker system df` を再取得する。共有レイヤーのため報告容量を単純合算せず、`df -h /System/Volumes/Data` の前後差を別途記録する。Docker Desktopのディスクイメージ回収は即時とは限らない。
