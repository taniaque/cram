#!/bin/sh
# Installs the guard for this clone. The active copy lives outside the repo, so editing
# the repo's copy on a branch does not change what is enforced.
# Usage: tools/guard/install.sh OPS_DIR
set -eu
ops=${1:?give a folder outside the repo}
root=$(git rev-parse --show-toplevel)
case "$(cd "$ops" && pwd)/" in "$root"/*) echo "OPS_DIR must be outside the repo" >&2; exit 1;; esac
hooks=$ops/hooks
mkdir -p "$hooks"
cp "$root/tools/guard/guard.py" "$hooks/guard.py"
for hook in pre-commit commit-msg pre-push; do
  printf '#!/bin/sh\nexec python3 -I "%s/guard.py" %s "$@"\n' "$hooks" "$hook" > "$hooks/$hook"
  chmod 755 "$hooks/$hook"
done
# Merges and rebases create commits too.
cp "$hooks/pre-commit" "$hooks/pre-merge-commit"
git config core.hooksPath "$hooks"
[ -f "$ops/private-words.txt" ] && git config cram.privateWords "$ops/private-words.txt"
echo "guard installed in $hooks"
