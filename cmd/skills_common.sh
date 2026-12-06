# Claude Code と Codex の plugin state の読み取りを共有する。
# caller は cmd/common.sh を source しておく。
# shellcheck shell=bash

# dotfiles marketplace から Claude Code と Codex にインストールする plugin。
DOTFILES_PLUGINS=(nozimin)
ALL_SKILL_GROUPS=standard,mattpocock,pstack

read_skill_groups() {
  local selection_file="$HOME/.config/dotfiles/skill-groups" groups
  if [ ! -e "$selection_file" ] && [ ! -L "$selection_file" ]; then
    printf '%s\n' "$ALL_SKILL_GROUPS"
    return 0
  fi
  if [ -f "$selection_file" ] && [ ! -L "$selection_file" ] &&
    groups="$(cat "$selection_file")"; then
    case "$groups" in
      ""|standard|mattpocock|pstack|standard,mattpocock|standard,pstack|mattpocock,pstack|"$ALL_SKILL_GROUPS")
        printf '%s\n' "$groups"
        return 0
        ;;
    esac
  fi
  error "スキルの選択を読み取れません: $selection_file"
  return 1
}

skills_marketplace_path() {
  if [ "$1" = "$ALL_SKILL_GROUPS" ]; then
    printf '%s\n' "$REPO_ROOT/lib/agents"
  else
    local config_root
    config_root="$(canonical_marketplace_path "$HOME/.config/dotfiles")" || return 1
    printf '%s/skill-marketplace\n' "$config_root"
  fi
}

canonical_marketplace_path() {
  [ -n "$1" ] || return 0
  python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

claude_plugin_state() {
  local plugin_name="$1" json state
  if ! json="$(claude plugin list --json)"; then
    error "Claude Code の plugin 状態を確認できませんでした"
    return 1
  fi
  if ! state="$(printf '%s\n' "$json" | python3 -c '
import json, sys
try:
    plugins = json.load(sys.stdin)
    if not isinstance(plugins, list):
        raise ValueError("expected a list")
    state = "missing"
    for plugin in plugins:
        if plugin.get("id") == sys.argv[1] and plugin.get("scope") == "user":
            state = "enabled" if plugin.get("enabled") else "disabled"
            break
    print(state)
except Exception:
    sys.exit(1)
' "$plugin_name@dotfiles")"; then
    error "Claude Code の plugin 状態 JSON を解析できませんでした"
    return 1
  fi
  printf '%s\n' "$state"
}

codex_plugin_list_json() {
  codex plugin list --marketplace dotfiles --available --json || {
    error "Codex の plugin 状態を確認できませんでした"
    return 1
  }
}

codex_plugin_state_from_json() {
  local json="$1" plugin_name="$2" state
  if ! state="$(printf '%s\n' "$json" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
    if not isinstance(data, dict) or not isinstance(data.get("installed"), list):
        raise ValueError("expected installed plugin list")
    state = "missing"
    for plugin in data["installed"]:
        if plugin.get("pluginId") == sys.argv[1]:
            state = "enabled" if plugin.get("enabled") else "disabled"
            break
    print(state)
except Exception:
    sys.exit(1)
' "$plugin_name@dotfiles")"; then
    error "Codex の plugin 状態 JSON を解析できませんでした"
    return 1
  fi
  printf '%s\n' "$state"
}

# Detect a known clone migration before querying a CLI whose old manifest may no longer load.
skills_repo_migration_pending() {
  local pointer="${HOME}/.config/dotfiles/repo" pointer_value
  { [ -e "${HOME}/.config/dotfiles/repo.migrating" ] || [ -L "${HOME}/.config/dotfiles/repo.migrating" ]; } && return 0
  pointer_value="$(skills_repo_pointer_value "$pointer")" || return 1
  case "$pointer_value" in
    /*) ;;
    *) return 1 ;;
  esac
  [ "$pointer_value" != "$REPO_ROOT" ]
}

# Match collect's repository pointer checks before setup reports skills ready.
skills_repo_pointer_is_usable() {
  skills_repo_pointer_matches "${HOME}/.config/dotfiles/repo" "$REPO_ROOT"
}

# cmd/setup uses the same state parsing as cmd/install_skills.
codex_cache_executable_modes_match() {
  python3 - "$1" "$2" <<'PY'
import os, stat, sys
source, cache = sys.argv[1:]
for root, dirs, files in os.walk(source, followlinks=False):
    rel_root = os.path.relpath(root, source)
    for name in files:
        src = os.path.join(root, name)
        rel = os.path.normpath(os.path.join(rel_root, name))
        dst = os.path.join(cache, rel)
        if os.path.islink(src) or not os.path.isfile(dst) or os.path.islink(dst):
            continue
        src_exec = stat.S_IMODE(os.stat(src).st_mode) & 0o111
        dst_exec = stat.S_IMODE(os.stat(dst).st_mode) & 0o111
        if src_exec != dst_exec:
            sys.exit(1)
sys.exit(0)
PY
}

# Codex は plugin.json の version 名でキャッシュを作り、version がなければ local を使う。
codex_plugin_cache_version() {
  python3 - "$REPO_ROOT/lib/agents/$1/.claude-plugin/plugin.json" <<'PY'
import json, re, sys
try:
    with open(sys.argv[1], encoding="utf-8") as f:
        version = json.load(f).get("version")
except Exception:
    version = None
print(version if isinstance(version, str) and re.fullmatch(r"[0-9A-Za-z._+-]+", version) else "local")
PY
}

codex_plugin_cache_matches() {
  local source="$2/$1" cache
  cache="${CODEX_HOME:-$HOME/.codex}/plugins/cache/dotfiles/$1/$(codex_plugin_cache_version "$1")"
  diff -qr "$source" "$cache" >/dev/null 2>&1 &&
    codex_cache_executable_modes_match "$source" "$cache"
}

skills_setup_step() {
  local needs_install=0 have_cli=0 plugin_name plugin_state codex_json codex_home="${CODEX_HOME:-$HOME/.codex}" pointer="${HOME}/.config/dotfiles/repo"
  local groups marketplace group
  if skills_repo_migration_pending; then
    warn "clone 移動または未完了の skills 移行を検出しました。現在の clone から cmd/install_skills を実行してください"
    return 2
  fi
  if { [ -e "$pointer" ] || [ -L "$pointer" ]; } &&
    { [ ! -f "$pointer" ] || [ -L "$pointer" ]; }; then
    warn "$pointer は symlink または通常ファイル以外です。内容を確認し、必要なら退避して通常ファイルに直してから cmd/setup を再実行してください。自動では置き換えません"
    return 2
  fi
  if [ -f "$pointer" ] && ! skills_repo_pointer_value "$pointer" >/dev/null; then
    warn "$pointer を読み取れないか、1 行の repo path ではありません。権限と内容を確認して手動で修復してから cmd/setup を再実行してください"
    return 2
  fi
  groups="$(read_skill_groups)" || return 1
  marketplace="$(skills_marketplace_path "$groups")" || return 1
  if [ "$groups" != "$ALL_SKILL_GROUPS" ] &&
    ! python3 "$REPO_ROOT/cmd/skill_selection.py" check "$REPO_ROOT/lib/agents" "$marketplace" "$groups"; then
    needs_install=1
  fi
  if command -v claude >/dev/null 2>&1; then
    have_cli=1
    plugin_state="$(claude_plugin_state pstack)" || return 1
    [ "$plugin_state" = missing ] || needs_install=1
    for plugin_name in "${DOTFILES_PLUGINS[@]}"; do
      plugin_state="$(claude_plugin_state "$plugin_name")" || return 1
      [ "$plugin_state" = enabled ] || needs_install=1
    done
  fi
  if command -v codex >/dev/null 2>&1; then
    have_cli=1
    [ ! -d "$codex_home/plugins/cache/dotfiles/pstack" ] || needs_install=1
    if [ ! -d "$codex_home" ]; then
      needs_install=1
    else
      codex_json="$(codex_plugin_list_json)" || return 1
      for plugin_name in "${DOTFILES_PLUGINS[@]}"; do
        plugin_state="$(codex_plugin_state_from_json "$codex_json" "$plugin_name")" || return 1
        if [ "$plugin_state" != enabled ] || ! codex_plugin_cache_matches "$plugin_name" "$marketplace"; then
          needs_install=1
        fi
      done
    fi
  fi
  if [ "$have_cli" -eq 0 ]; then
    warn "Claude Code と Codex が見つからないため、skills をスキップしました"
    return 2
  fi
  if [ -t 0 ] && [ -t 1 ]; then
    printf '%s\n' "インストール対象のスキルグループ"
    if [ -n "$groups" ]; then
      local -a selected_groups
      IFS=, read -r -a selected_groups <<< "$groups"
      for group in "${selected_groups[@]}"; do
        printf '  - nozimin:%s:*\n' "$group"
      done
    else
      printf '  %s\n' "選択されているグループはありません"
    fi
    if ask_yes_no "インストールするスキルを変更しますか？"; then
      "$REPO_ROOT/cmd/install_skills" --change-selection
      return $?
    elif [ "$?" -eq 2 ]; then
      warn "skills をスキップしました"
      return 2
    fi
  fi
  if [ "$needs_install" -eq 0 ] && ! skills_repo_pointer_is_usable; then
    needs_install=1
  fi
  if [ "$needs_install" -eq 0 ]; then
    return 0
  fi
  if [ ! -t 0 ] || [ ! -t 1 ]; then
    ask_yes_no "Claude Code と Codex のスキルを登録・更新し、必要に応じて dotfiles の場所を保存しますか？" || {
      warn "skills をスキップしました"
      return 2
    }
  fi
  "$REPO_ROOT/cmd/install_skills" --keep-selection
}
