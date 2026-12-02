#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "用法: $0 '<新的 Surge 订阅 URL>'"
  exit 1
fi

NEW_URL="$1"
if [[ ! "$NEW_URL" =~ ^https?://([^/]+) ]]; then
  echo "错误: URL 必须以 http:// 或 https:// 开头"
  exit 1
fi
NEW_HOST="${BASH_REMATCH[1]}"
NEW_HOST="${NEW_HOST%%:*}"

SURGE_PROFILES="$HOME/Library/Application Support/Surge/Profiles"
PROFILE="$SURGE_PROFILES/MySurge.conf"
CUSTOM_RULES="$SURGE_PROFILES/custom-rules.dconf"
SURGE_CLI="/Applications/Surge.app/Contents/Applications/surge-cli"

if [[ ! -f "$PROFILE" ]]; then
  echo "错误: 未找到主配置文件 $PROFILE（请先运行 ./install.sh '<订阅 URL>'）"
  exit 1
fi

BACKUP="${PROFILE}.bak.$(date +%Y%m%d%H%M%S)"
cp "$PROFILE" "$BACKUP"
echo "已备份旧配置 -> $BACKUP"

# 仅替换 [Proxy] / [Proxy Group] / [Host] 中的远程 #!include 链接，不动 [General] 和 [Rule]
python3 - "$PROFILE" "$NEW_URL" <<'PY'
import re, sys
path, new_url = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
updated, count = re.subn(r'^#!include\s+https?://\S+$', f'#!include {new_url}', text, flags=re.M)
if count == 0:
    print("错误: 未在配置中找到远程 #!include 行", file=sys.stderr)
    sys.exit(1)
with open(path, "w", encoding="utf-8") as f:
    f.write(updated)
print(f"已更新 {count} 处远程 #!include 订阅链接")
PY

# 自动把新订阅域名加入强制直连列表（如果尚未存在）
if [[ -f "$CUSTOM_RULES" ]] && ! grep -qF "DOMAIN,${NEW_HOST},DIRECT" "$CUSTOM_RULES"; then
  python3 - "$CUSTOM_RULES" "$NEW_HOST" <<'PY'
import sys
path, host = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    text = f.read()
marker = "# --- 强制订阅域名直连 ---\n"
rule = f"DOMAIN,{host},DIRECT\n"
if marker in text:
    text = text.replace(marker, marker + rule, 1)
else:
    text = text.rstrip("\n") + "\n" + rule
with open(path, "w", encoding="utf-8") as f:
    f.write(text)
print(f"已自动添加订阅域名直连规则: DOMAIN,{host},DIRECT")
PY
fi

# 如果 Surge 正在运行，自动触发重载以拉取新订阅
if [[ -x "$SURGE_CLI" ]]; then
  "$SURGE_CLI" reload && echo "已触发 Surge 重新加载配置（如有新订阅，请顺手点一下「更新外部资源」）" || true
fi

# 如果 iCloud Drive 中已部署 iOS 配置，同步刷新 MySurge-iOS.conf
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
ICLOUD_IOS_CONF="$HOME/Library/Mobile Documents/iCloud~com~nssurge~inc/Documents/MySurge-iOS.conf"
if [[ -f "$ICLOUD_IOS_CONF" && -x "$REPO_DIR/deploy-ios.sh" ]]; then
  echo ""
  echo "检测到 iCloud Drive 中的 Surge iOS 配置，正在同步更新..."
  "$REPO_DIR/deploy-ios.sh" "$NEW_URL"
fi
