#!/usr/bin/env bash
set -u
if [[ "$(uname -s)" != Darwin || -n "${SSH_CONNECTION:-}${SSH_CLIENT:-}${SSH_TTY:-}" ]]; then
  printf '%s\n' '対象のローカルmacOS上で実行してください。' >&2
  exit 2
fi
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_ANALYTICS=1
export HOMEBREW_NO_INSTALL_CLEANUP=1
run() {
  printf '\n=== %s ===\n' "$*"
  "$@"
  local rc=$?
  if [[ $rc -ne 0 ]]; then printf '[exit=%s]\n' "$rc"; fi
  return 0
}
run sw_vers
run df -h /System/Volumes/Data
if command -v brew >/dev/null 2>&1; then
  run brew --version
  run brew leaves -r
  run brew leaves -p
  run brew list --formula
  run brew list --cask
  run brew tap
  run brew doctor
  run brew missing
  run brew outdated
  run brew autoremove --dry-run
  run brew cleanup --dry-run
else
  printf '\nHomebrew not found; skipped.\n'
fi
if command -v docker >/dev/null 2>&1; then
  if [[ -n "${DOCKER_HOST:-}" || -n "${DOCKER_CONTEXT:-}" ]]; then
    printf '\nDocker environment override present; skipped.\n'
  else
    context=$(docker context show 2>/dev/null) || context=''
    endpoint=$(docker context inspect "$context" --format '{{.Endpoints.docker.Host}}' 2>/dev/null) || endpoint=''
    if [[ "$context" == desktop-linux && "$endpoint" == "unix://$HOME/.docker/run/docker.sock" ]]; then
      if docker --host "$endpoint" info --format '{{.ServerVersion}}' >/dev/null 2>&1; then
        run docker --host "$endpoint" system df -v
        run docker --host "$endpoint" ps -a --format '{{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}'
        run docker --host "$endpoint" image ls
        run docker --host "$endpoint" volume ls --filter dangling=true
      else
        printf '\nDocker Desktop unavailable; skipped.\n'
      fi
    else
      printf '\nDocker context is not the recognized local Desktop socket; skipped. Verify manually.\n'
    fi
  fi
else
  printf '\nDocker not found; skipped.\n'
fi
