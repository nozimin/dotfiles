# 個人Macの設定・認証・最終検証

## 現在の既定方針

- Homebrew版curl、社内itandi-engineer-toolsとその必要依存、MySQL Client 8.4、Docker Desktop、Google Cloud CLIを維持する。Postman Desktopは維持し、Postman CLIは不要という現時点の方針を尊重する。Python等の複数バージョンは依存を確認してから扱う。
- GitHubはHTTPS認証を利用する。SSH鍵の登録・再発行を提案する前に社内方針を確認する。既存のSSH鍵は踏み台など他用途があり得るため削除しない。
- 社内TapはHTTPS URL、必要なFormulaのみのtrustを優先する。社内ポリシーの内容を推測で断定しない。

## 認証と設定

- `gh auth status`（トークン表示オプションなし）で確認する。`git config --get-all credential.helper` を確認する。remote URLの確認はユーザー情報や認証情報をマスクして扱う。`git ls-remote origin HEAD` は読み取り確認だがネットワーク接続と認証が必要。
- `gh config set git_protocol https --host github.com` はホスト全体に影響し、`gh auth setup-git --hostname github.com` はGitの認証ヘルパーを変更する。必要性を確認し、承認後に実施する。既存のSSH remoteは必要なリポジトリだけ個別変更する。秘密鍵やトークンを出力・保存しない。
- PATH、削除したCLIの初期化、別ファイルのsource、asdf shimsを確認する。dotfilesの既存構造を尊重する。設定の全量をログへ出さず、秘密を含まない必要箇所だけ確認する。バックアップを取って承認後に編集し、新規シェルで検証する。バックアップの秘密情報にも注意する。
- macOS更新は `softwareupdate --list` で候補確認。再起動、業務時間、会社の管理ポリシーを考慮し、インストールは明示承認後のみ。証明書警告はOS更新・管理方針を先に確認し、証明書ストアを直接変更しない。

## Brewfile

- 既存ファイルを保護し、まず別の一時ファイルへ `brew bundle dump --file=PATH` を実行して差分を確認する。認証情報を含むURLがないか確認する。
- 社内Tap URLがHTTPSであること、必要なFormulaの信頼設定を再現できることを確認する。`trusted: true` などの構文は現行Homebrewのヘルプ・公式文書で確認し、個別信頼が可能な場合のみ利用する。dumpが信頼設定を保持するとは仮定しない。
- 承認後にバックアップして置換する。`brew bundle check --file=PATH` で確認する。`brew bundle cleanup --force` でBrewfile外のものを削除しない。

## 最終検証

- `zsh -n ~/.zshrc`、新規シェルでのPATHとCLIバージョンを確認する。Git、gh、curl、mysql、aws、aws-vault、gcloud、python3、asdf、task、shellcheck、shfmt、Docker/Composeなど現在利用中のCLIを対象にする。
- `gcloud` のコンポーネント更新はインストール方式に合った手順を確認し、承認後に行う。Homebrew管理物の更新方式と競合させない。
- AWS、VPN、BigQuery、GitHubの認証、実際の開発環境（bukkakun、mikumari等）起動は必要に応じて個別に確認する。クラウドに対する変更操作はしない。未検証を成功として扱わない。
