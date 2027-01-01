#!/bin/bash
# Stops private notes, personal paths, secrets and stray networking from reaching the public repository.
# Usage: scripts/check-public.sh            checks every tracked file
#        scripts/check-public.sh --staged   checks what is about to be committed (scripts/link-private.sh installs this)
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit
if [ "${1:-}" = "--staged" ]; then files=$(git diff --cached --name-only --diff-filter=ACMR); else files=$(git ls-files); fi
[ -z "$files" ] && exit 0
bad=0
say() { echo "check-public: $1" >&2; bad=1; }

while IFS= read -r f; do
  case "$f" in
    private/*|CLAUDE.md|CLAUDE.local.md|.claude/*|.remember/*|.impeccable/*) say "$f belongs in private/" ;;
  esac
done <<< "$files"

text() { while IFS= read -r f; do [ -f "$f" ] && [ "$f" != scripts/check-public.sh ] && grep -Iq . "$f" 2>/dev/null && printf '%s\0' "$f"; done <<< "$files"; }
hits=$(text | xargs -0 grep -nE '/Users/[a-z]|/private/tmp|-----BEGIN [A-Z ]*PRIVATE KEY-----$|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|sk-ant-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16}' 2>/dev/null | cut -c1-160)
[ -n "$hits" ] && say "personal paths or keys:
$hits"

# Pluck promises to go online only for the update check and the extra reader, so only those two files may use the network.
net=$(text | xargs -0 grep -lE 'URLSession|NWConnection|NSURLConnection|CFSocket|getaddrinfo|import Network\b' 2>/dev/null | grep '^Sources/' | grep -vE '^Sources/Pluck/Updates/(Updater|ReaderDownload)\.swift$')
[ -n "$net" ] && say "networking outside Updates: $net"
# The command for Terminal talks to the open app over a socket that is a file. The other kinds go onto a network.
net=$(text | xargs -0 grep -nE 'AF_INET|PF_INET|sockaddr_in|inet_(addr|pton)|gethostby' 2>/dev/null | grep '^Sources/' | cut -c1-160)
[ -n "$net" ] && say "a socket that goes onto a network: $net"
net=$(text | xargs -0 grep -nE '\b(Darwin\.)?socket\([^)]*SOCK_' 2>/dev/null | grep '^Sources/' | grep -v 'AF_UNIX' | cut -c1-160)
[ -n "$net" ] && say "a socket that isn't a file: $net"
# Off the grid has to mean that: whoever makes a connection asks the setting first.
for f in Sources/Pluck/Updates/Updater.swift Sources/Pluck/Updates/ReaderDownload.swift; do
  [ "$(grep -c 'URLSession(configuration' "$f")" -le "$(grep -cE 'blocksInternet else \{ throw' "$f")" ] || say "a connection that ignores Off the grid: $f"
done

[ "$bad" = 0 ] && [ "${1:-}" != "--staged" ] && echo "Nothing private in $(echo "$files" | wc -l | tr -d ' ') files."
exit $bad
