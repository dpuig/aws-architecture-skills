#!/usr/bin/env bash
# Build the Agensi listing zip: SKILL.md at the root, plugin contents beside it.
#
# Packs only git-TRACKED files from HEAD (via `git archive`), so the ~650 MB
# per-fixture .terraform provider caches, plans and local corpora can never
# leak into the upload. Commit before building — uncommitted edits are ignored.
#
# Usage: packaging/agensi/build.sh            -> dist/aws-architecture-<version>.zip
set -euo pipefail

repo="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
cd "$repo"

plugin=plugins/aws-architecture
version="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$plugin/.claude-plugin/plugin.json")"
limit_mb=50

if [ -n "$(git status --porcelain -- "$plugin" packaging VERIFICATION.md LICENSE NOTICE)" ]; then
  echo "warning: uncommitted changes in packaged paths — the zip is built from HEAD, not the working tree" >&2
fi

stage="$(mktemp -d)"
trap 'chmod -R u+w "$stage" 2>/dev/null; rm -rf "$stage"' EXIT
root="$stage/aws-architecture"
mkdir -p "$root"

git archive HEAD "$plugin" | tar -x -C "$stage"
cp -R "$stage/$plugin/." "$root/"
for f in LICENSE NOTICE VERIFICATION.md CATALOG_VERSION; do git show "HEAD:$f" > "$root/$f"; done
git show "HEAD:packaging/agensi/SKILL.md" > "$root/SKILL.md"
rm -rf "$root/.claude-plugin"            # Claude Code plugin manifest; not used by SKILL.md agents
chmod +x "$root"/scripts/*.sh "$root"/skills/*/scripts/* "$root"/skills/*/tests/run.sh 2>/dev/null || true

# Guards: SKILL.md at root, no provider caches, size under Agensi's limit.
[ -f "$root/SKILL.md" ] || { echo "error: SKILL.md missing from zip root" >&2; exit 1; }
if find "$root" -name .terraform -o -name '*.tfstate*' -o -name tf.plan | grep -q .; then
  echo "error: Terraform working state found in package" >&2; exit 1
fi

mkdir -p dist
out="$repo/dist/aws-architecture-$version.zip"
rm -f "$out" 2>/dev/null || true
(cd "$root" && zip -qrX "$out" .)

size_mb=$(( $(wc -c < "$out") / 1024 / 1024 ))
[ "$size_mb" -lt "$limit_mb" ] || { echo "error: ${size_mb} MB exceeds ${limit_mb} MB" >&2; exit 1; }
echo "built $out ($(du -h "$out" | cut -f1), $(unzip -l "$out" | tail -1 | awk '{print $2}') files)"
