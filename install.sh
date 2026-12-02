#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
SURGE_PROFILES="$HOME/Library/Application Support/Surge/Profiles"
ICLOUD_SURGE_DIR="$HOME/Library/Mobile Documents/iCloud~com~nssurge~inc/Documents"
SURGE_CLI="/Applications/Surge.app/Contents/Applications/surge-cli"

TARGET_CONF="$SURGE_PROFILES/MySurge.conf"
TARGET_RULES="$SURGE_PROFILES/custom-rules.dconf"

SUB_URL="${1:-}"

# 如果未显式传入订阅链接，尝试从本机已有 MySurge.conf 中自动沿用
if [[ -z "$SUB_URL" && -f "$TARGET_CONF" ]]; then
  SUB_URL="$(python3 - "$TARGET_CONF" <<'PY'
import re, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    m = re.search(r'^#!include\s+(https?://\S+)$', f.read(), flags=re.M)
print(m.group(1) if m else "")
PY
)"
fi

if [[ -z "$SUB_URL" ]]; then
  echo "首次在这台 Mac 安装，请传入 Surge 订阅链接："
  echo "  $0 'https://你的订阅链接'"
  exit 1
fi

if [[ ! "$SUB_URL" =~ ^https?://([^/]+) ]]; then
  echo "错误: 订阅 URL 必须以 http:// 或 https:// 开头"
  exit 1
fi
SUB_HOST="${BASH_REMATCH[1]}"
SUB_HOST="${SUB_HOST%%:*}"

mkdir -p "$SURGE_PROFILES"

# 1. 渲染 MySurge.conf
TMP_CONF="$(mktemp)"
python3 - "$REPO_DIR/profiles/MySurge.conf.template" "$TMP_CONF" "$SUB_URL" <<'PY'
import sys
src, dst, url = sys.argv[1], sys.argv[2], sys.argv[3]
with open(src, "r", encoding="utf-8") as f:
    text = f.read()
text = text.replace("{{SUBSCRIPTION_URL}}", url)
with open(dst, "w", encoding="utf-8") as f:
    f.write(text)
PY

if [[ -f "$TARGET_CONF" ]] && ! cmp -s "$TMP_CONF" "$TARGET_CONF"; then
  BACKUP="${TARGET_CONF}.bak.$(date +%Y%m%d%H%M%S)"
  cp "$TARGET_CONF" "$BACKUP"
  echo "已备份旧配置 -> $BACKUP"
fi
mv "$TMP_CONF" "$TARGET_CONF"
chmod 600 "$TARGET_CONF"
echo "已部署 $TARGET_CONF"

# 2. 渲染 custom-rules.dconf（自动适配当前 Mac 仓库路径与 iCloud 路径）
TMP_RULES="$(mktemp)"
python3 - "$REPO_DIR/profiles/custom-rules.dconf.template" "$TMP_RULES" "$REPO_DIR" "$ICLOUD_SURGE_DIR" "$SUB_HOST" <<'PY'
import os, sys
src, dst, repo_dir, icloud_dir, sub_host = sys.argv[1:6]
with open(src, "r", encoding="utf-8") as f:
    lines = f.read().splitlines()

out = []
missing_icloud = []
for line in lines:
    rendered = line.replace("{{REPO_DIR}}", repo_dir).replace("{{ICLOUD_SURGE_DIR}}", icloud_dir)
    if "{{ICLOUD_SURGE_DIR}}" in line and not line.lstrip().startswith("#"):
        # 检查本机是否存在该 iCloud 规则文件，避免未登录 iCloud 的 Mac 启动报错
        for name in ("x.list", "tw.list"):
            p = os.path.join(icloud_dir, name)
            if p in rendered and not os.path.exists(p):
                rendered = "# [本机未同步 iCloud，已临时注释] " + rendered
                missing_icloud.append(p)
    out.append(rendered)

text = "\n".join(out) + "\n"
direct_rule = f"DOMAIN,{sub_host},DIRECT"
if direct_rule not in text:
    marker = "# --- 强制订阅域名直连 ---\n"
    if marker in text:
        text = text.replace(marker, marker + direct_rule + "\n", 1)
    else:
        text += direct_rule + "\n"

with open(dst, "w", encoding="utf-8") as f:
    f.write(text)

if missing_icloud:
    print("提示: 以下 iCloud 规则文件在本机不存在，已自动注释（开启 iCloud Drive 同步后重新运行 install.sh 即可恢复）：")
    for p in missing_icloud:
        print(f"  - {p}")
PY

if [[ -f "$TARGET_RULES" ]] && ! cmp -s "$TMP_RULES" "$TARGET_RULES"; then
  BACKUP="${TARGET_RULES}.bak.$(date +%Y%m%d%H%M%S)"
  cp "$TARGET_RULES" "$BACKUP"
  echo "已备份旧自定义规则 -> $BACKUP"
fi
mv "$TMP_RULES" "$TARGET_RULES"
chmod 600 "$TARGET_RULES"
echo "已部署 $TARGET_RULES"

# 3. 安装通用模块
cp "$REPO_DIR/profiles/my-general.sgmodule" "$SURGE_PROFILES/my-general.sgmodule"
cp "$REPO_DIR/profiles/ntp-direct.sgmodule" "$SURGE_PROFILES/ntp-direct.sgmodule"
echo "已部署模块: my-general.sgmodule, ntp-direct.sgmodule"

# 4. 如果 Surge 正在运行，自动切换/重载并开启模块
if [[ -x "$SURGE_CLI" ]]; then
  if "$SURGE_CLI" status >/dev/null 2>&1; then
    "$SURGE_CLI" switch-profile MySurge >/dev/null 2>&1 || "$SURGE_CLI" reload >/dev/null 2>&1 || true
    "$SURGE_CLI" module enable "NTP Direct" "My General Hardening" >/dev/null 2>&1 || true
    echo "已通知 Surge 切换/重载 MySurge 并启用模块（首次部署请再点一次「更新外部资源」拉取节点，并在策略组里选好 🎯 各组默认节点）"
  else
    echo "提示: 当前未检测到运行中的 Surge，启动 Surge 后切换到 MySurge 配置即可。"
  fi
fi
