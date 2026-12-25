#!/usr/bin/env bash
# Validates the tracked repository contents without executing or installing
# anything from them (see the comment at the top of .github/workflows/ci.yml for
# what is checked). Run from the repository root: `just check`.
# zsh and ShellCheck must already be installed when files need them.
set -euo pipefail

lists="$(mktemp -d)"
trap 'rm -rf "${lists}"' EXIT

if [ ! -f README.md ]; then
  echo "::error file=README.md::README.md is missing."
  exit 1
fi
if ! LC_ALL=C grep -q '[^[:space:]]' README.md; then
  echo "::error file=README.md::README.md is empty."
  exit 1
fi
echo "README.md has content."

kinds=(zsh bash sh json toml gitconfig)
for kind in "${kinds[@]}"; do : > "${lists}/${kind}"; done
while IFS= read -r -d '' f; do
  if [ ! -f "${f}" ] || [ -L "${f}" ]; then continue; fi
  base="${f##*/}"
  first="$(head -n 1 -- "${f}" || true)"
  kind=""
  case "${first}" in
    '#!'*zsh*) kind="zsh" ;;
    '#!'*bash*) kind="bash" ;;
    '#!'*/sh | '#!'*/sh\ * | '#!'*'env sh'* | '#!'*dash*) kind="sh" ;;
  esac
  if [ -z "${kind}" ]; then
    case "${base}" in
      *.zsh | .zshrc | .zshenv | .zprofile | .zlogin | .zlogout) kind="zsh" ;;
      *.bash | .bashrc | .bash_profile | .bash_login | .bash_logout | .bash_aliases) kind="bash" ;;
      *.sh | .profile) kind="sh" ;;
      *.json) kind="json" ;;
      *.toml) kind="toml" ;;
      .gitconfig | *.gitconfig) kind="gitconfig" ;;
    esac
  fi
  if [ -n "${kind}" ]; then
    printf '%s\0' "${f}" >> "${lists}/${kind}"
  fi
done < <(git ls-files -z)
total=0
for kind in "${kinds[@]}"; do
  n="$(tr -cd '\0' < "${lists}/${kind}" | wc -c | tr -d ' ')"
  total=$((total + n))
  echo "${kind}: ${n}"
done
if [ "${total}" -eq 0 ]; then
  echo "::notice title=Syntax::No shell or configuration files are tracked yet."
fi

need() {
  command -v "$1" >/dev/null || { echo "::error::$1 is required to validate these files; install it (CI installs it before this script runs)."; exit 1; }
}
if [ -s "${lists}/zsh" ]; then need zsh; zsh --version; fi
if [ -s "${lists}/bash" ] || [ -s "${lists}/sh" ]; then
  need shellcheck
  bash --version | head -n 1
  shellcheck --version | sed -n 2p
fi

status=0
fail() { echo "::error file=$1::$2"; status=1; }
while IFS= read -r -d '' f; do
  # -f: read no startup files; -n: parse without executing.
  zsh -f -n -- "${f}" || fail "${f}" "zsh syntax error"
done < "${lists}/zsh"
while IFS= read -r -d '' f; do
  bash --noprofile --norc -n -- "${f}" || fail "${f}" "bash syntax error"
  shellcheck --shell=bash -- "${f}" || fail "${f}" "ShellCheck findings"
done < "${lists}/bash"
while IFS= read -r -d '' f; do
  sh -n -- "${f}" || fail "${f}" "POSIX sh syntax error"
  shellcheck --shell=sh -- "${f}" || fail "${f}" "ShellCheck findings"
done < "${lists}/sh"
while IFS= read -r -d '' f; do
  python3 -I -c 'import json, sys; json.load(open(sys.argv[1], encoding="utf-8"))' "${f}" \
    || fail "${f}" "invalid JSON"
done < "${lists}/json"
while IFS= read -r -d '' f; do
  python3 -I -c 'import sys, tomllib; tomllib.load(open(sys.argv[1], "rb"))' "${f}" \
    || fail "${f}" "invalid TOML"
done < "${lists}/toml"
while IFS= read -r -d '' f; do
  git config --file "${f}" --no-includes --list >/dev/null || fail "${f}" "invalid Git config"
done < "${lists}/gitconfig"
exit "${status}"
