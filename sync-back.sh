#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SURGE_PROFILES="$HOME/Library/Application Support/Surge/Profiles"
ICLOUD_SURGE_DIR="$HOME/Library/Mobile Documents/iCloud~com~nssurge~inc/Documents"

SRC_CONF="$SURGE_PROFILES/MySurge.conf"
SRC_RULES="$SURGE_PROFILES/custom-rules.dconf"

if [[ ! -f "$SRC_CONF" || ! -f "$SRC_RULES" ]]; then
  echo "错误: 未找到 $SRC_CONF 或 $SRC_RULES"
  exit 1
fi

# 1. 回写 MySurge.conf -> 脱敏模板（绝不把订阅 Token 写入仓库）
python3 - "$SRC_CONF" "$REPO_DIR/profiles/MySurge.conf.template" <<'PY'
import re, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, "r", encoding="utf-8") as f:
    text = f.read()
text = re.sub(r'^#!include\s+https?://\S+$', '#!include {{SUBSCRIPTION_URL}}', text, flags=re.M)
with open(dst, "w", encoding="utf-8") as f:
    f.write(text)
PY

# 2. 回写 custom-rules.dconf -> 路径模板
python3 - "$SRC_RULES" "$REPO_DIR/profiles/custom-rules.dconf.template" "$REPO_DIR" "$ICLOUD_SURGE_DIR" <<'PY'
import sys
src, dst, repo_dir, icloud_dir = sys.argv[1:5]
with open(src, "r", encoding="utf-8") as f:
    text = f.read()
text = text.replace(repo_dir, "{{REPO_DIR}}").replace(icloud_dir, "{{ICLOUD_SURGE_DIR}}")
with open(dst, "w", encoding="utf-8") as f:
    f.write(text)
PY

# 3. 回写模块
[[ -f "$SURGE_PROFILES/my-general.sgmodule" ]] && cp "$SURGE_PROFILES/my-general.sgmodule" "$REPO_DIR/profiles/my-general.sgmodule"
[[ -f "$SURGE_PROFILES/ntp-direct.sgmodule" ]] && cp "$SURGE_PROFILES/ntp-direct.sgmodule" "$REPO_DIR/profiles/ntp-direct.sgmodule"

echo "已从 Surge Profiles 脱敏同步回仓库，当前变更："
git -C "$REPO_DIR" status -s
echo ""
echo "确认无误后执行："
echo "  cd \"$REPO_DIR\" && git add -A && git commit -m 'chore: sync surge rules' && git push"
