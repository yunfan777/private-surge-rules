# Private Surge Rules & Profiles

个人 Surge Mac 配置与自定义规则仓库。订阅链接和 Token **不会**存入 Git（模板中使用 `{{SUBSCRIPTION_URL}}` 占位），可安全在多台 Mac（如 MacBook + Mac mini）间同步。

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

## 2. 两台 Mac 日常同步

### 在 A 机改了规则想同步到 B 机
- **如果改了仓库里的 `*.list`**：直接 `git add -A && git commit -m '...' && git push`。
- **如果通过 Surge UI 改了 `custom-rules.dconf` 或 `MySurge.conf`**：
  ```bash
  ./sync-back.sh
  git add -A && git commit -m "chore: sync surge rules" && git push
  ```

### 在 B 机拉取最新配置
```bash
git pull
./install.sh
```
> 不需要再次传订阅链接，`install.sh` 会自动沿用 B 机现有的订阅 URL 并热重载 Surge。

## 3. 机场更换订阅域名

不要在 Surge 里重新下载覆盖配置，只需在每台 Mac 跑一行：
```bash
./update-sub.sh 'https://新的 Surge 订阅链接'
```
