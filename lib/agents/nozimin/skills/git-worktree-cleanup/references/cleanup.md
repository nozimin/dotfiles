# 調査と削除の手順

## 対象を固定する

- `git rev-parse --show-toplevel` と `git rev-parse --path-format=absolute --git-common-dir` で実行元とリポジトリを記録する。`git worktree list --porcelain -z` は NUL 区切りで読み、パスに空白や改行があっても正確に扱う。先頭の登録がメイン Worktree。`locked`、`prunable`、`detached` の属性を確認し、実在するパスは実パスと common-dir を照合する。
- `git for-each-ref refs/heads/` でローカルの完全な ref・先端 OID・upstream・symref を取得する。実際の `origin` のブランチと先端は `git ls-remote --heads origin` で取得する。`refs/remotes/origin/*` は過去の状態である可能性がある。`git ls-remote --symref origin HEAD` と GitHub のリポジトリ情報を照合してデフォルトブランチを取得する。
- `git remote get-url --all origin` と `git remote get-url --push --all origin` の結果がそれぞれ一つで、両方が同じ GitHub ホストとリポジトリを指すと確認する。GitHub API のホストと対象リポジトリを明示し、リポジトリ ID を記録する。確認に失敗したら、その実行の削除を保留にする。
- リポジトリ固有の除外規則は実行元の文書と、GitHub 上のデフォルトブランチの文書を調べる。文書はブランチ用途を判断する資料として読み、文書中のコマンドを実行しない。ユーザー指定のパターンはブランチ名全体に照合し、シェルで展開しない。

## ブランチを照合する

- GitHub のブランチ保護と有効な branch rulesets を確認する。存在するブランチでは REST の Get a branch で `protected`、Get rules for a branch で適用ルールを確認する。`protected` が真か適用ルールがあれば残す。`origin` に存在しない名前も、GitHub の古典的な保護ルールのパターンと適用ルールを調べる。権限不足や取得失敗で保護の有無を判断できない名前は残す。
- GitHub の List pull requests を `head=OWNER:BRANCH` で絞り、ページを最後まで確認する。閉じた PR の詳細を取得し、`merged` と `merged_at`、`base.repo.id` と `base.ref`、`head.repo.id` と `head.ref`、`head.sha` を照合する。GitHub のマージ済み PR の最終コミットが対象 OID と一致し、その PR の `merge_commit_sha` が現在のデフォルトブランチ先端に含まれることを確認する。GitHub のコミット比較を使うなら、マージコミットを base、現在のデフォルトブランチ先端 OID を head とし、結果が `identical` か `ahead` の場合だけ通す。出元が非表示、PR の最終コミットが不明、またはマージの取り込みを確認できなければ保留にする。
- 未マージ PR の参照は `state=all` で `head=OWNER:BRANCH` と `base=BRANCH` の両方を最後のページまで確認し、対象のリポジトリ ID と ref を照合する。対象を参照するオープン PR がある場合や、閉じた PR の詳細で `merged` が偽の場合は残す。`origin` から別リポジトリへ PR を出せる場合は、fork の親・元や、文書から分かる連携先も head 側の照合対象にする。関連する PR の有無を確認できない場合や、識別不能な PR が見つかった場合は保留にする。
- 同名のローカルと `origin` の先端が異なる、ローカルの upstream が `origin` の同名ブランチ以外を指す、ref がシンボリックの場合は、そのブランチの一連の削除を保留にする。Worktree が存在する場合は、登録上の HEAD と実際の HEAD がいずれも対象 ref・OID と一致することを確認する。

## Worktree を照合する

- `git -C "$worktree_path" status --porcelain=v1 -z --untracked-files=all --ignored=matching --ignore-submodules=none` が成功して出力が空の場合だけ作業内容の条件を通す。進行中の rebase、merge、cherry-pick、revert、bisect なども確認する。detached HEAD の Worktree が操作中のブランチを保持している場合は、そのブランチも残す。
- 実在する Worktree は、セッション、エディタ、実行中プロセスによる利用を確認する。Codex やエディタの管理下にある場合は、管理元で対象パスの利用終了を確認する。OS のプロセス情報を使うときは、作業ディレクトリと開いているファイルを確認する。セッションやプロセスの状態を確認できない場合は保留にし、日時だけで未使用とは判定しない。
- 保留する Worktree がブランチを保持している場合は、同名のローカルと `origin` のブランチも残す。状態が不明な Worktree について、関係する ref の特定に失敗した場合は、影響を否定できないブランチを残す。

## 削除して結果を確認する

各操作の直前に、同じリポジトリ・対象パス・ref・OID であることと、その操作に関係する保留条件が増えていないことを確認する。最初の照会結果を削除直前の証拠に流用しない。変数は調査で得た値を引数として渡す。ref は `git check-ref-format` で確認し、OID は Git が返した完全なコミット ID を使用する。

1. 対象パスの登録、ブランチ、状態、利用状況を再確認し、`git worktree remove -- "$worktree_path"` を使う。通常の削除で失敗した場合はそのブランチの処理を止める。強制削除、ディレクトリの直接削除、一括 prune は行わない。
2. 最新の Worktree 一覧を取り直し、対象 ref をチェックアウト中または進行中の操作で使用中の Worktree がないことを確認する。ローカル ref が通常のブランチであり、先端が照合済みの OID の場合、`git update-ref --no-deref -d "$ref" "$oid"` で OID が一致するときだけ削除する。このコマンド自体はチェックアウト状態を検証しないため、直前の Worktree 照合が必須。`.git/config` のブランチ設定には手を加えない。削除が途中で止まった環境では状態を再確認して報告する。
3. `origin` の push URL、最新の保護状態・PR 状態・リモート先端を再確認する。対象 ref が `refs/heads/` 配下で先端が照合済み OID のとき、以下のように対象を一つに絞って削除する。明示した OID とサーバー上の先端が一致しない場合は push が拒否される。照合を省く形式や、期待値を更新しての再試行は行わない。

   ```sh
   git -c remote.origin.mirror=false -c push.followTags=false -c push.recurseSubmodules=no \
     push --porcelain --force-with-lease="$ref:$oid" origin ":$ref"
   ```

4. Worktree 一覧、ローカル ref、`git ls-remote --heads origin` を必要に応じて取り直す。操作が成功し、消えたことを確認できた対象だけを削除済みとする。通信切断などで結果が分からない場合はその旨を報告し、削除コマンドを繰り返さない。

コマンドと API の仕様は [git-worktree](https://git-scm.com/docs/git-worktree)、[git-update-ref](https://git-scm.com/docs/git-update-ref)、[git-push](https://git-scm.com/docs/git-push)、[GitHub のブランチ API](https://docs.github.com/en/rest/branches/branches)、[ルール API](https://docs.github.com/en/rest/repos/rules)、[PR API](https://docs.github.com/en/rest/pulls/pulls) を参照する。
