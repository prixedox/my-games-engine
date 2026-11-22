#!/usr/bin/env bash
# Publishes addons/engine as the `addon` branch, the one games pull with git subtree.
set -euo pipefail
cd "$(dirname "$0")/.."
git branch -f addon "$(git subtree split --prefix=addons/engine)"
echo "addon branch -> $(git rev-parse --short addon)"
