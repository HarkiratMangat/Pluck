#!/bin/bash
# For maintainers. Puts the private notes repository into private/, where this repository ignores it, links its CLAUDE.md
# where Claude Code looks for one, and checks every commit for anything that should have stayed private or belongs on a branch.
# Usage: scripts/link-private.sh [git url]    the url is needed only the first time on a Mac
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -d private/.git ]; then
  git clone "${1:?which private repository? give its git url}" private
fi
[ -f private/CLAUDE.md ] && ln -sfn private/CLAUDE.md CLAUDE.md
hooks=$(git rev-parse --git-path hooks)
mkdir -p "$hooks"
cat > "$hooks/pre-commit" <<'HOOK'
#!/bin/bash
[ "$(git symbolic-ref --short -q HEAD)" = main ] && { echo "main only takes squashed pull requests. Start a branch: git switch -c feat/name" >&2; exit 1; }
exec scripts/check-public.sh --staged
HOOK
chmod +x "$hooks/pre-commit"
echo "Linked. Public and private changes are committed separately: git, and git -C private."
