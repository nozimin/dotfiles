# Agent Skills

## インストールするスキルを選ぶ

ターミナルから `cmd/install_skills` を実行する。初期状態では `nozimin:standard:*`、`nozimin:mattpocock:*`、`nozimin:pstack:*` がすべて選択されている。上下キーで移動し、Space で選択を切り替え、`submit` で Enter を押す。キャンセルは `q` または Esc。

選択は `~/.config/dotfiles/skill-groups` に保存される。ターミナルで `cmd/setup` を実行すると、保存済みの選択（初回は全グループ）が表示される。「インストールするスキルを変更しますか？」で `Y` または Enter を押すと、その選択を初期状態にして選択画面が開く。`n` なら表示された対象で進む。非対話実行では保存済みの選択を使う。

部分選択の配布先は `~/.config/dotfiles/skill-marketplace`。選択を外したグループは両 CLI の配布対象から外れる。実行中の Claude Code には `/reload-plugins` で反映し、Codex は新しいセッションで確認する。

## 仕組み

dotfiles の skills は Claude Code 形式の plugin にまとめ、Claude Code と Codex の両方にインストールする。marketplace 名は `dotfiles` で、`nozimin@dotfiles`（`lib/agents/nozimin/`）を入れる。独自スキルは `nozimin:standard:<名前>`、同梱した mattpocock/skills と pstack はそれぞれ `nozimin:mattpocock:<名前>` と `nozimin:pstack:<名前>` で呼び出す。Codex では先頭に `$`、Claude Code では `/` を付ける。

- Claude Code は登録されたローカル marketplace を直接読む。部分選択で配布元を更新した後は、`cmd/setup` または `cmd/install_skills --keep-selection` で配布先を同期し、Claude Code で `/reload-plugins` を実行する。
- Codex CLI は marketplace を `~/.codex/plugins/cache/dotfiles/<plugin>/<version>/` にコピーする。`<version>` は `.claude-plugin/plugin.json` の `version`（`nozimin` は未指定なので `local`）。`lib/agents/<plugin>/` に変更があれば、`cmd/install_skills` がコピーを入れ直す。
- 両方ともユーザー全体にインストールするため、どのディレクトリからでも使える。
- Agent Skills はユーザーごとに 1 組の Claude Code / Codex profile で管理する。初回に使った設定 root は `~/.config/dotfiles/skills-profile` に記録し、`CLAUDE_CONFIG_DIR` または `CODEX_HOME` を別 root に切り替えた installer は global repo pointer を変更する前に停止する。custom root を初めて使う場合も、その root を以後の全移行で使う。profile が記録済みなら、同じ profile で marketplace が外れている場合は再登録できる。初回記録前の既存環境を更新するときは、既存登録がある profile を指定する。sidecar に登録先があるのに選択した profile では登録が見つからない場合は、安全のため停止する。profile ごとの repo pointer は未対応。
- `cmd/install_skills` は何度実行してもよい。登録済みの手順は `ok` を出して飛ばす。marketplace が以前の clone の場所を指している場合は、現在の clone に登録し直すか確認する。
- Claude Code と Codex の両方が見つからない場合は、lock や profile binding を作らずに skills をスキップする。既存の pointer、sidecar、移行 marker も保持するため、CLI が PATH に戻ってから同じ installer を実行できる。
- clone の場所を切り替える場合は、Claude Code と Codex の marketplace 変更を始める前に一度確認する。断ると両 CLI の設定と `~/.config/dotfiles/repo` はそのまま。切り替え中にエラーが起きたときは repo pointer を更新せず、`~/.config/dotfiles/repo.migrating` を残す。この marker がある間は `collect` が停止し、違う clone を誤操作しない。エラーを直した後に移行先 clone から `cmd/install_skills` を再実行して移行を完了する。Claude と Codex の最後に登録した marketplace path は、それぞれ `~/.config/dotfiles/claude-marketplace` と `~/.config/dotfiles/codex-marketplace` に記録する。初回セットアップ（repo pointer がまだない状態）で見つからなかった CLI は `unused` と記録し、後の clone 移行で未使用 CLI を省略できる。既存設定で登録先が不明な CLI は、移行時に PATH から見つからなければ他方の CLI や repo pointer を変更する前に停止する。CLI を PATH に戻して再実行する。以前の版で Claude の path 記録がない場合も、古い repo pointer または未完了 marker があれば同様に停止する。
- `cmd/install_skills` と `scripts/with-repo-lock` は `cmd/skills_lock.sh` の `mkdir` lock を共有し、preflight から pointer/marker の更新、または承認された書き込みまでを同時実行から守る。`with-repo-lock` は最初に記録した repo path と pointer を照合し、移行中 marker があれば書き込みを行わない。通常終了では lock を自動で外す。プロセスが強制終了した場合は owner PID が残るので、終了済みと確認してからエラーに表示された `rm -rf ~/.config/dotfiles/install_skills.lock` を実行し、再試行する。owner 情報がない・壊れている、または別 host の lock の場合は自動削除しない。
- `cmd/setup` は選択を変更した場合や、プラグインの更新・登録が必要な場合に `cmd/install_skills` を実行する。clone 移動または未完了 migration marker を検出したときは skills を失敗扱いにせず skip として案内し、移動先の `cmd/install_skills` を実行する。Agent Skill から Terminal.app で setup を続けるときは `cmd/setup --expect-repo <確認済みrepo path>` を使う。この checked mode は lock 内で pointer と移行 marker を確認し、setup 中に `install_skills` が呼ばれる場合は child installer が親の lock を確認して借りる。

インストール時に clone の canonical absolute path（`pwd -P` と一致する絶対パス）を 1 行で `~/.config/dotfiles/repo` に保存する。空の通常ファイルは未初期化として扱い、`cmd/setup` の確認後に再生成する。`cmd/setup` と `collect` は同じ条件で pointer を検証するため、相対パス、複数行、symlink 経由の clone path は使わない。消失した旧 clone の絶対 path は setup が CLI の状態を照会する前に移行案内として検出する。pointer が symlink または通常ファイル以外、読み取れない、または複数行なら `cmd/setup` は確認前に停止するので、権限と内容を確認して必要なら手動で退避・修復する。skill と同梱スクリプトはこの場所から dotfiles を見つけるため、Codex のキャッシュから起動しても動作する。

## 既存環境からの移行

以前の clone に未追跡の `.agents/skills/sync-to-dotfiles/` がある場合、Git の merge では削除されない。新しい plugin をインストールして動作を確認した後、旧ディレクトリにローカルの変更がないか調べる。

```sh
git status --short -- .agents/skills/sync-to-dotfiles
diff -ru .agents/skills/sync-to-dotfiles lib/agents/nozimin/skills/sync-to-dotfiles
```

必要なローカル変更は先に保存する。古いコピーだと確認できたら、Codex が再発見しないよう `.agents/skills/` の外へ移動するか、不要なら削除する。`cmd/install_skills` は未追跡ファイルを自動では消さない。

## 呼び出し

CLI ごとに明示呼び出しの記法が異なる。

- Claude Code: `/nozimin:standard:sync-to-dotfiles`
- Codex CLI: `$nozimin:standard:sync-to-dotfiles`（CLI の `/skills` で一覧を確認し、`$` で skill を選ぶ）

`vuln-check`（[lib/vuln-check.md](vuln-check.md)）も同じで、Claude Code は `/nozimin:standard:vuln-check`、Codex CLI は `$nozimin:standard:vuln-check`。

`review-report`（[lib/review-report.md](review-report.md)）も同じで、Claude Code は `/nozimin:standard:review-report`、Codex CLI は `$nozimin:standard:review-report`。

[`mac-maintenance`](agents/nozimin/skills/mac-maintenance/SKILL.md) はローカル Mac の Homebrew、Docker、ディスク容量、開発 CLI を点検する。Claude Code は `/nozimin:standard:mac-maintenance`、Codex CLI は `$nozimin:standard:mac-maintenance` で呼び出す。削除や設定変更は、対象と影響を確認して承認した後に実行する。

[`git-worktree-cleanup`](agents/nozimin/skills/git-worktree-cleanup/SKILL.md) は現在のリポジトリで、不要と確認できた追加 Worktree・ローカルブランチ・`origin` のブランチを削除する。Claude Code は `/nozimin:standard:git-worktree-cleanup`、Codex CLI は `$nozimin:standard:git-worktree-cleanup` で呼び出す。呼び出しでその回の削除を承認し、削除結果と保留理由を受け取る。残したいブランチ名やパターンを呼び出し時に指定できる。

pstack は plugin 名が `pstack` なので、Claude Code は `/pstack:poteto-mode`、Codex CLI は `$pstack:poteto-mode` で呼び出す。最初に `/pstack:setup-pstack` で使うモデルを選ぶと、`~/.claude/rules/pstack-models.md` に書き込まれる。使い方は同梱の [README](agents/pstack/README.md) と [guide](agents/pstack/docs/guide/README.md) を参照する。上流は Claude Code 用のアダプタ（[docs/harness/claude-code.md](agents/pstack/docs/harness/claude-code.md)）だけを用意しており、Codex 用の対応表はない。

Codex では `agents/openai.yaml` の `policy.allow_implicit_invocation: false` を使い、明示的に選んだときだけ skill を実行する。`SKILL.md` の `disable-model-invocation: true` は Claude Code の同じ動作のために残す。

## skill の追加

`lib/agents/nozimin/skills/<名前>/SKILL.md` を追加する。明示呼び出しだけにする skill には、Codex 用に `agents/openai.yaml` も置く。

```yaml
policy:
  allow_implicit_invocation: false
```

Claude Code は `/reload-plugins` で反映し、Codex は `cmd/install_skills` を再実行してキャッシュを更新する。

スキルにスクリプトや参照ファイルを同梱するときは、`SKILL.md` があるディレクトリからの相対パスで記述する（例: `scripts/collect`）。Claude Code の `${CLAUDE_SKILL_DIR}` のような製品固有変数は使わない。実行時は agent の skill 一覧に表示された `SKILL.md` の場所を基準に解決する。

## 同梱スキルの更新

`docs/skills/` は `grilling`、`grill-with-docs`、`domain-modeling`、`pstack` と MIT ライセンス表示の管理元・出典記録である。`lib/agents/nozimin/` は CLI に配布するプラグインである。

上流スキルを更新するときは `docs/skills/` と対応する `lib/agents/nozimin/` の両方を手動で更新し、`docs/skills/UPSTREAM.md` の固定コミットと差分説明も直してからコミットする。MIT ライセンス表示の変更も両方に手動で反映する。

`cmd/install_skills` は管理元と配布コピーを比較する。内容、追加、削除、欠損、ファイル種別の違いを見つけると対象パスを警告するが、配布コピーは変更・削除せず、CLI の通常インストールと Codex キャッシュの更新を続ける。警告が出たら差分を確認し、意図した変更なら両方のコピーを手動で揃える。Codex キャッシュを更新するときは、その後に `cmd/install_skills` を再実行する。
