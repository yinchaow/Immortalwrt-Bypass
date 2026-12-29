#!/usr/bin/env bash
set -euo pipefail

# Executed inside the ImmortalWrt source root BEFORE `./scripts/feeds update -a`.

# Remove duplicate entries if re-run locally
sed -i '/passwall_packages/d' feeds.conf.default
sed -i '/passwall2/d' feeds.conf.default

cat >> feeds.conf.default <<'EOF'
src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main
src-git passwall2 https://github.com/Openwrt-Passwall/openwrt-passwall2.git;main
EOF

echo "[01-feeds] Updated feeds.conf.default:"
tail -n 10 feeds.conf.default
