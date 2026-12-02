# Private Surge Rules & Profiles

个人 Surge（Mac + iOS）配置与自定义规则仓库。订阅链接和 Token **不会**存入 Git（模板中使用 `{{SUBSCRIPTION_URL}}` 占位），可安全在多台设备间同步。

## 1. 新 Mac / Mac mini 首次部署

```bash
git clone git@github.com:yunfan777/private-surge-rules.git ~/surge-rule
cd ~/surge-rule
./install.sh 'https://你的 Surge 订阅链接'
```

部署完成后：
1. 在 Surge 菜单点一次 **「更新外部资源」** 拉取节点和规则集。
2. 在策略组里为 `🎯 Claude`、`🎯 GitHub`、`🎯 AdsPower` 等自定义组选一次你想要的默认节点（Surge 会记住选择，以后节点改名/改倍率不再报错）。

> 如果 Mac mini 登录了同一 Apple ID 并开启 iCloud Drive，`x.list` 和 `tw.list` 会自动生效；未登录时 `install.sh` 会自动注释这两行避免启动报错。

## 2. Surge iOS（iPhone / iPad）同步部署

在任意一台登录了 iCloud Drive 的 Mac 上执行：

```bash
./deploy-ios.sh
```

脚本会自动：
- 读取本机 `MySurge.conf` 的订阅链接（也可手动传参 `./deploy-ios.sh '<订阅链接>'`）
- 剔除 Mac 专属项（`PROCESS-NAME`、`IN-PORT`、`socks5-listen`、`🎯 AdsPower` 等）
- 将路径转换为 Surge iOS 兼容的 iCloud 根目录相对路径
- 生成 `MySurge-iOS.conf`、`custom-rules-ios.dconf` 以及被引用的 `.list` 和 `ntp-direct.sgmodule` 到 `iCloud Drive/Surge`（不动你原有的 `x.list`、`tw.list`、`TAG.conf`）

等 iCloud 同步后，在 iPhone / iPad 的 Surge 中切换到 **`MySurge-iOS`** 即可。

## 3. 多设备日常同步

### 在 A 机改了规则想同步到 B 机和 iOS
- **如果改了仓库里的 `*.list`**：
  ```bash
  ./deploy-ios.sh   # 同步到 iCloud 给 Surge iOS
  git add -A && git commit -m "chore: update rules" && git push
  ```
- **如果通过 Surge Mac UI 改了 `custom-rules.dconf` 或 `MySurge.conf`**：
  ```bash
  ./sync-back.sh    # 脱敏回写模板
  ./deploy-ios.sh   # 同步生成到 iCloud 给 Surge iOS
  git add -A && git commit -m "chore: sync surge rules" && git push
  ```

### 在另一台 Mac（如 Mac mini）拉取最新配置
```bash
git pull
./install.sh
```
> 不需要再次传订阅链接，`install.sh` 会自动沿用本机已有订阅并热重载 Surge。

## 4. 机场更换订阅域名

不要在 Surge 里重新下载覆盖配置，只需跑一行（会自动同时刷新 Mac 和 iCloud iOS 配置）：
```bash
./update-sub.sh 'https://新的 Surge 订阅链接'
```
