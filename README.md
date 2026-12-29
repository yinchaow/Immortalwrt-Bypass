# ImmortalWrt x86_64 旁路由 GitHub Actions 编译工程

面向 **RouterOS 主路由 + ImmortalWrt 旁路由（纯科学上网）** 场景的精简全源码编译仓库。

## 方案概览

| 项目 | 选型 |
| --- | --- |
| 硬件平台 | `x86_64` 虚拟机（PVE / ESXi / Unraid 等） |
| 源码分支 | `immortalwrt/immortalwrt` · `openwrt-25.12`（`apk` 包管理） |
| 镜像格式 | `SquashFS + EFI`（`combined-efi.img.gz`，512MB 根分区，支持 `sysupgrade` 与一键重置） |
| 代理插件 | `luci-app-passwall2` + 中文语言包（`dnsmasq-full` + `nftables`） |
| 代理内核 | `xray-core`（原生 `VLESS+XHTTP`）、`hysteria`（`Hysteria2`）、`sing-box`（备用）、`geoview`、`v2ray-geoip`、`v2ray-geosite` |
| 主题与工具 | `luci-theme-argon`、`luci-app-argon-config`、`curl`、`htop`、`nano`、`ip-full`、`bind-dig`、BBR |
| 网络策略 | 仅 IPv4 旁路由透明代理（`TPROXY` / `MASQUERADE`），运行时关闭 LAN DHCP 与 IPv6 RA/DHCPv6 |
| 触发频率 | 手动触发（`workflow_dispatch`）+ 每周一 `04:00`（UTC+8）自动编译 |
| 产物发布 | GitHub Releases（自动保留最近 5 个版本）+ Workflow Artifacts（保留 14 天） |

> 说明：编译期保留内核 IPv6 符号以避免 `dnsmasq-full` / `xray-core` / `uhttpd` 等组件依赖异常；实际 IPv6 与 DHCP 在首次开机的 `uci-defaults` 中按配置关闭，同时保留回环地址避免服务报错。

## 目录结构

```text
.
├── .github/workflows/build-immortalwrt.yml   # GitHub Actions 自动编译与发布工作流
├── configs/x86_64-bypass.config              # 精简 x86_64 旁路由种子配置
├── scripts/
│   ├── 01-feeds.sh                           # 添加 passwall_packages / passwall2 feeds
│   ├── 02-dedup-and-themes.sh                # 清理冲突旧包并拉取最新 Argon 主题
│   └── 03-customize.sh                       # 读取 Secrets 生成首次开机配置与 sysctl
├── .gitignore
└── README.md
```

## 隐私与可选 GitHub Secrets

本仓库**不包含任何真实内网 IP、网关、密码、SSH 公钥或节点订阅**。如需出厂即带旁路由网络配置，请在 GitHub 仓库 `Settings -> Secrets and variables -> Actions` 中按需添加：

| Secret 名称 | 说明 | 未设置时的默认行为 |
| --- | --- | --- |
| `BYPASS_HOSTNAME` | 主机名 | `ImmortalWrt-Bypass` |
| `LAN_IP` | 旁路由静态 IPv4（例如 `<旁路由IP>`） | 保持 ImmortalWrt 官方默认 IP |
| `LAN_NETMASK` | 子网掩码 | `255.255.255.0` |
| `LAN_GATEWAY` | 主路由网关 IPv4（即 RouterOS 内网地址） | 不设置 |
| `LAN_DNS` | 旁路由自身上游 DNS（空格分隔） | 不设置 |
| `DISABLE_LAN_DHCP` | 是否关闭 LAN DHCPv4/v6 | `true` |
| `DISABLE_LAN_IPV6` | 是否关闭 LAN IPv6 分配并删除 `wan6` | `true` |
| `ENABLE_LAN_MASQ` | 是否在 `lan` 防火墙区域开启 `MASQUERADE` 与 `mtu_fix` | `true` |
| `REMOVE_WAN_INTERFACES` | 单网口旁路由是否删除 `wan`/`wan6` | `false` |
| `ROOT_PASSWORD` | 明文 root 密码（CI 内即时计算 SHA-512 哈希） | 保持默认 |
| `ROOT_PASSWORD_HASH` | 预计算的 `/etc/shadow` 哈希（优先级高于 `ROOT_PASSWORD`） | 保持默认 |
| `SSH_PUBLIC_KEY` | 写入 `/etc/dropbear/authorized_keys` 的 SSH 公钥 | 不写入 |

## 如何使用

1. 将本仓库推送到你的 GitHub 公开仓库（公开仓库免费享无限 Actions 分钟数；推送前确认未提交任何敏感信息）。
2. 确保仓库 `Settings -> Actions -> General -> Workflow permissions` 已允许 `Read and write permissions`（工作流已声明 `contents: write`）。
3. 进入 `Actions` -> 选择 `Build ImmortalWrt x86_64 Bypass Router` -> 点击 `Run workflow` 手动触发首次编译。
   - 若需要排查配置或依赖问题，可勾选 `ssh` 开启 `tmate` 临时调试会话。
4. 编译完成后在 `Releases` 下载 `*combined-efi.img.gz` 与 `firmware.sha256`。

## 虚拟机部署与升级要点

- **首次安装（PVE / Unraid / ESXi）**：
  - 解压 `gzip -d *combined-efi.img.gz` 得到 `.img`；
  - PVE 可用 `qm importdisk <VMID> <image.img> <storage>` 导入磁盘；
  - 虚拟机 BIOS 类型选择 **OVMF (UEFI)**，网卡推荐 **VirtIO**（ESXi 可选 `vmxnet3` / `e1000e`）；
  - 首次开机后通过 `https` / `http` 登录 LuCI（Argon 主题），配置 **PassWall2** 节点（`VLESS+XHTTP` 选 `Xray`，`Hysteria2` 选 `Hysteria2` 或 `Xray`）。
- **日常升级**：
  - 直接在 ImmortalWrt 后台「系统 -> 备份与升级」上传新版 `combined-efi.img.gz`（勾选保留配置即可）。
  - 注意：`openwrt-25.12` 使用 `apk` 包管理器，不再使用旧版 `opkg`。
- **RouterOS 配合建议**：
  - 通过 RouterOS DHCP Option 或指定设备的网关/DNS 指向旁路由 IP；
  - 或在 RouterOS 中使用 Address List + Mangle/策略路由，仅让指定设备或流量经过旁路由（主路由断电/维护或旁路由重启时更方便切换）。
