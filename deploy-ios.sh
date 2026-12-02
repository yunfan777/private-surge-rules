#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
MAC_CONF="$HOME/Library/Application Support/Surge/Profiles/MySurge.conf"
ICLOUD_SURGE_DIR="$HOME/Library/Mobile Documents/iCloud~com~nssurge~inc/Documents"
SURGE_CLI="/Applications/Surge.app/Contents/Applications/surge-cli"

TARGET_CONF="$ICLOUD_SURGE_DIR/MySurge-iOS.conf"
TARGET_RULES="$ICLOUD_SURGE_DIR/custom-rules-ios.dconf"

if [[ ! -d "$ICLOUD_SURGE_DIR" ]]; then
  echo "错误: 未找到 Surge iCloud Drive 目录: $ICLOUD_SURGE_DIR"
  echo "请确认本机已登录 Apple ID 并开启 iCloud Drive。"
  exit 1
fi

SUB_URL="${1:-}"

# 未显式传入订阅链接时，优先沿用本机 Mac MySurge.conf 的链接，其次沿用 iCloud 已有 MySurge-iOS.conf
for candidate in "$MAC_CONF" "$TARGET_CONF"; do
  if [[ -z "$SUB_URL" && -f "$candidate" ]]; then
    SUB_URL="$(python3 - "$candidate" <<'PY'
import re, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    m = re.search(r'^#!include\s+(https?://\S+)$', f.read(), flags=re.M)
print(m.group(1) if m else "")
PY
)"
  fi
done

if [[ -z "$SUB_URL" ]]; then
  echo "未检测到已有订阅链接，请手动传入："
  echo "  $0 'https://你的 Surge 订阅链接'"
  exit 1
fi

if [[ ! "$SUB_URL" =~ ^https?://([^/]+) ]]; then
  echo "错误: 订阅 URL 必须以 http:// 或 https:// 开头"
  exit 1
fi
SUB_HOST="${BASH_REMATCH[1]}"
SUB_HOST="${SUB_HOST%%:*}"

# 1. 生成 iOS 专用主配置 MySurge-iOS.conf（自动剔除 Mac 专属项）
python3 - "$REPO_DIR/profiles/MySurge.conf.template" "$TARGET_CONF" "$SUB_URL" <<'PY'
import re, sys
src, dst, url = sys.argv[1:4]
with open(src, "r", encoding="utf-8") as f:
    lines = f.read().splitlines()

mac_only_general_keys = {
    "http-listen",
    "socks5-listen",
    "external-controller-access",
    "tls-provider",
    "network-framework",
}

section = ""
out = []
for line in lines:
    stripped = line.strip()
    if stripped.startswith("[") and stripped.endswith("]"):
        section = stripped
        out.append(line)
        continue

    if section == "[General]":
        m = re.match(r'^([A-Za-z0-9_-]+)\s*=', stripped)
        if m and m.group(1) in mac_only_general_keys:
            continue

    if section == "[Proxy Group]" and stripped.startswith("🎯 AdsPower"):
        continue

    rendered = line.replace("{{SUBSCRIPTION_URL}}", url)
    if section == "[Rule]":
        rendered = rendered.replace("#!include custom-rules.dconf", "#!include custom-rules-ios.dconf")
        rendered = rendered.replace("Profiles/custom-rules.dconf", "iCloud Drive/Surge/custom-rules-ios.dconf")
    out.append(rendered)

with open(dst, "w", encoding="utf-8") as f:
    f.write("\n".join(out) + "\n")
PY
echo "已生成 $TARGET_CONF"

# 2. 生成 iOS 专用自定义规则 custom-rules-ios.dconf（剔除 PROCESS-NAME / IN-PORT / terminal-direct.list，全部改为 iCloud 根目录相对路径）
REFERENCED_LISTS="$(python3 - "$REPO_DIR/profiles/custom-rules.dconf.template" "$TARGET_RULES" "$SUB_HOST" <<'PY'
import re, sys
src, dst, sub_host = sys.argv[1:4]
with open(src, "r", encoding="utf-8") as f:
    lines = f.read().splitlines()

out = []
referenced = []
skip_comment_keywords = ("AdsPower", "终端与开发工具直连")

for line in lines:
    stripped = line.strip()
    if stripped.startswith("IN-PORT,") or stripped.startswith("PROCESS-NAME,"):
        continue
    if "terminal-direct.list" in stripped:
        continue
    if stripped.startswith("#") and any(k in stripped for k in skip_comment_keywords):
        continue

    # 将 {{REPO_DIR}}/xxx.list -> xxx.list
    m = re.search(r'\{\{REPO_DIR\}\}/([^,\s"]+)', line)
    if m and not stripped.startswith("#"):
        referenced.append(m.group(1))
    rendered = line.replace("{{REPO_DIR}}/", "")

    # 将 "{{ICLOUD_SURGE_DIR}}/x.list" -> x.list
    rendered = re.sub(r'"?\{\{ICLOUD_SURGE_DIR\}\}/([^,"]+)"?', r'\1', rendered)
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

for name in dict.fromkeys(referenced):
    print(name)
PY
)"
echo "已生成 $TARGET_RULES"

# 3. 同步被引用的本地 .list 文件和 ntp-direct.sgmodule 到 iCloud Drive 根目录（不动已有 x.list / tw.list / TAG.conf）
copied=()
while IFS= read -r list_name; do
  [[ -z "$list_name" ]] && continue
  if [[ -f "$REPO_DIR/$list_name" ]]; then
    cp "$REPO_DIR/$list_name" "$ICLOUD_SURGE_DIR/$list_name"
    copied+=("$list_name")
  else
    echo "警告: 仓库中未找到引用的规则文件: $list_name"
  fi
done <<< "$REFERENCED_LISTS"

if [[ -f "$REPO_DIR/profiles/ntp-direct.sgmodule" ]]; then
  cp "$REPO_DIR/profiles/ntp-direct.sgmodule" "$ICLOUD_SURGE_DIR/ntp-direct.sgmodule"
  copied+=("ntp-direct.sgmodule")
fi

echo "已同步到 iCloud Drive/Surge: ${copied[*]}"

echo ""
echo "iOS 端使用步骤：等 iCloud 同步几秒后，在 iPhone/iPad 的 Surge 中切换到 MySurge-iOS 配置，点一次「更新外部资源」并为 🎯 策略组选好默认节点即可。"
