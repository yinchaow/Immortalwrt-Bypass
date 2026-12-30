#!/usr/bin/env bash
set -euo pipefail

# Executed inside the ImmortalWrt source root AFTER `./scripts/feeds update -a`
# and BEFORE `./scripts/feeds install -a`.

# 1. Remove conflicting proxy/geodata packages from upstream feeds so
#    passwall_packages always provides the exact versions PassWall2 expects.
rm -rf feeds/packages/net/{xray-core,v2ray-geodata,sing-box,chinadns-ng,dns2socks,hysteria,ipt2socks,microsocks,naiveproxy,shadowsocks-rust,shadowsocksr-libev,simple-obfs,tcping,v2ray-plugin,xray-plugin,geoview,shadow-tls,smartdns}

# 2. Upgrade golang feed to 1.27.x (required by latest xray-core in passwall_packages;
#    ImmortalWrt openwrt-25.12 ships go 1.26.x).
rm -rf feeds/packages/lang/golang
git clone --depth=1 -b 27.x https://github.com/sbwml/packages_lang_golang.git feeds/packages/lang/golang

# 3. Remove bundled themes/configs in feeds/luci (if present) and install
#    latest Argon, Aurora, Kucat, and Alpha themes + config apps.
rm -rf feeds/luci/themes/{luci-theme-argon,luci-theme-aurora,luci-theme-kucat,luci-theme-alpha}
rm -rf feeds/luci/applications/{luci-app-argon-config,luci-app-aurora-config,luci-app-alpha-config}
rm -rf package/custom/{luci-theme-argon,luci-app-argon-config,luci-theme-aurora,luci-app-aurora-config,luci-theme-kucat,luci-theme-alpha,luci-app-alpha-config}

mkdir -p package/custom
git clone --depth=1 https://github.com/jerrykuku/luci-theme-argon.git package/custom/luci-theme-argon
git clone --depth=1 https://github.com/jerrykuku/luci-app-argon-config.git package/custom/luci-app-argon-config
git clone --depth=1 https://github.com/eamonxg/luci-theme-aurora.git package/custom/luci-theme-aurora
git clone --depth=1 https://github.com/eamonxg/luci-app-aurora-config.git package/custom/luci-app-aurora-config
git clone --depth=1 https://github.com/sirpdboy/luci-theme-kucat.git package/custom/luci-theme-kucat
git clone --depth=1 https://github.com/derisamedia/luci-theme-alpha.git package/custom/luci-theme-alpha
git clone --depth=1 https://github.com/derisamedia/luci-app-alpha-config.git package/custom/luci-app-alpha-config

echo "[02-dedup-and-themes] Done."
