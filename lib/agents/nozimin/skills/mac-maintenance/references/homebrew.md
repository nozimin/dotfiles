# Homebrewの点検・整理

- `brew leaves -r` と `brew leaves -p`、`brew list --formula`、`brew list --cask`、`brew tap` を用いる。leafの数と全Formula数を区別する。Caskの旧名・別名が同じアプリを指す場合は重複インストールと決めつけない。
- 削除候補ごとに `brew uses --installed --recursive FORMULA`、`brew deps --installed FORMULA`、`brew info FORMULA` を確認する。社内Tapが信頼されず無視されていると依存情報が不完全になるため、信頼設定の問題を先に解消する。
- `brew uninstall --dry-run FORMULA...` で自動削除される依存まで確認する。dry-runの対応状況は `brew uninstall --help` で確認し、未対応なら実削除に置き換えない。外部ランタイムやネイティブ拡張が共有ライブラリへリンクしている可能性を確認する。必要に応じ `brew linkage --test`、対象Mach-Oへの `otool -L`、asdf/rbenv/pyenvのインストール状況、設定の参照箇所を調査する。全ディスクの無差別走査はしない。
- とくにOpenSSL、Python、libyaml、libffi、MySQLクライアントなどは、brewの依存グラフ外でも使われ得る。以前OpenSSLの自動削除でrbenvのRubyが起動不能になったため、外部ランタイムのリンクと削除後の起動を確認する。必要なライブラリの復元を提案し、ランタイム削除を勝手に選ばない。
- `brew autoremove --dry-run` と `brew cleanup --dry-run` で候補を確認する。実行時の自動削除の範囲が承認を超えそうなら停止し、対応バージョンで `HOMEBREW_NO_AUTOREMOVE=1` が利用可能か確認して自動削除を抑制する。`--force` や `--ignore-dependencies` を通常手順で使用しない。
- 循環依存は実際のインストール済みメタデータと現在のFormula定義を区別する。互い以外に依存元がなく、直接使用もなく、同時削除のdry-runが正常なら候補とする。必要なパッケージならメタデータ修復や再インストールを別途提案する。
- 初回診断では `HOMEBREW_NO_AUTO_UPDATE=1 brew outdated` で、手元のメタデータを基に更新候補を確認する。メタデータの更新が必要なら、承認後に `brew update` を実行し、候補を取り直す。バージョンや依存への影響を提示し、対象の承認後に `brew upgrade` を実行する。未信頼Tapがあれば診断範囲に含められなかったことを報告する。必要なFormula単位の信頼を優先し、社内承認を確認する。
- 操作後は `brew missing`、`brew doctor`、`brew autoremove --dry-run`、`brew outdated` と関連CLIで検証する。警告は全文を確認して扱う。
