#!/usr/bin/env bash
set -euo pipefail

# Executed inside the ImmortalWrt source root AFTER `./scripts/feeds install -a`.
# Generates runtime first-boot UCI defaults strictly from environment variables
# (populated from GitHub Secrets during CI). Zero sensitive data is committed.

sh_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

# ---- Optional build-time variables (all safe defaults if unset) ----
BYPASS_HOSTNAME="${BYPASS_HOSTNAME:-ImmortalWrt-Bypass}"
LAN_IP="${LAN_IP:-}"
LAN_NETMASK="${LAN_NETMASK:-255.255.255.0}"
LAN_GATEWAY="${LAN_GATEWAY:-}"
LAN_DNS="${LAN_DNS:-}"
DISABLE_LAN_DHCP="${DISABLE_LAN_DHCP:-true}"
DISABLE_LAN_IPV6="${DISABLE_LAN_IPV6:-true}"
ENABLE_LAN_MASQ="${ENABLE_LAN_MASQ:-true}"
REMOVE_WAN_INTERFACES="${REMOVE_WAN_INTERFACES:-false}"
ROOT_PASSWORD="${ROOT_PASSWORD:-}"
ROOT_PASSWORD_HASH="${ROOT_PASSWORD_HASH:-}"
SSH_PUBLIC_KEY="${SSH_PUBLIC_KEY:-}"

mkdir -p files/etc/uci-defaults files/etc/sysctl.d

# Enable IPv4 forwarding and BBR congestion control
cat > files/etc/sysctl.d/99-bypass.conf <<'EOF'
net.ipv4.ip_forward=1
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
EOF

# Optional SSH authorized key injection
if [ -n "$SSH_PUBLIC_KEY" ]; then
  mkdir -p files/etc/dropbear
  printf '%s\n' "$SSH_PUBLIC_KEY" > files/etc/dropbear/authorized_keys
  chmod 700 files/etc/dropbear
  chmod 600 files/etc/dropbear/authorized_keys
  echo "[03-customize] Injected SSH public key (content hidden)."
fi

# Generate password hash only when a plain password secret is supplied
COMPUTED_HASH=""
if [ -n "$ROOT_PASSWORD_HASH" ]; then
  COMPUTED_HASH="$ROOT_PASSWORD_HASH"
  echo "[03-customize] Will apply root password hash from secret."
elif [ -n "$ROOT_PASSWORD" ]; then
  COMPUTED_HASH="$(printf '%s' "$ROOT_PASSWORD" | openssl passwd -6 -stdin)"
  echo "[03-customize] Computed SHA-512 root password hash from secret."
fi

# Write first-boot uci-defaults script
{
  cat <<EOF
#!/bin/sh
set -e

BYPASS_HOSTNAME=$(sh_quote "$BYPASS_HOSTNAME")
LAN_IP=$(sh_quote "$LAN_IP")
LAN_NETMASK=$(sh_quote "$LAN_NETMASK")
LAN_GATEWAY=$(sh_quote "$LAN_GATEWAY")
LAN_DNS=$(sh_quote "$LAN_DNS")
DISABLE_LAN_DHCP=$(sh_quote "$DISABLE_LAN_DHCP")
DISABLE_LAN_IPV6=$(sh_quote "$DISABLE_LAN_IPV6")
ENABLE_LAN_MASQ=$(sh_quote "$ENABLE_LAN_MASQ")
REMOVE_WAN_INTERFACES=$(sh_quote "$REMOVE_WAN_INTERFACES")
ROOT_HASH=$(sh_quote "$COMPUTED_HASH")
EOF

  cat <<'EOF'

# Hostname & China timezone
uci -q set system.@system[0].hostname="$BYPASS_HOSTNAME"
uci -q set system.@system[0].zonename='Asia/Shanghai'
uci -q set system.@system[0].timezone='CST-8'
uci commit system

# Set Aurora as default LuCI theme (fallback to Argon) & Simplified Chinese language
if [ -d /www/luci-static/aurora ]; then
  uci -q set luci.main.mediaurlbase='/luci-static/aurora'
elif [ -d /www/luci-static/argon ]; then
  uci -q set luci.main.mediaurlbase='/luci-static/argon'
fi
uci -q set luci.main.lang='zh_cn'
uci commit luci

# Static LAN IP / Gateway / DNS (only applied when LAN_IP secret is set)
if [ -n "$LAN_IP" ]; then
  uci -q set network.lan.proto='static'
  uci -q set network.lan.ipaddr="$LAN_IP"
  uci -q set network.lan.netmask="$LAN_NETMASK"
  if [ -n "$LAN_GATEWAY" ]; then
    uci -q set network.lan.gateway="$LAN_GATEWAY"
  fi
  if [ -n "$LAN_DNS" ]; then
    uci -q delete network.lan.dns
    for dns in $LAN_DNS; do
      uci add_list network.lan.dns="$dns"
    done
  fi
fi

# IPv4-only bypass router settings (keep loopback IPv6 intact for core stability)
if [ "$DISABLE_LAN_IPV6" = "true" ]; then
  uci -q set network.lan.ipv6='0'
  uci -q set network.lan.delegate='0'
  uci -q delete network.lan.ip6assign
  uci -q delete network.wan6
fi

if [ "$REMOVE_WAN_INTERFACES" = "true" ]; then
  uci -q delete network.wan
  uci -q delete network.wan6
fi
uci commit network

# Disable DHCPv4/v6/RA/NDP on LAN (RouterOS manages DHCP)
if [ "$DISABLE_LAN_DHCP" = "true" ]; then
  uci -q set dhcp.lan.ignore='1'
  uci -q set dhcp.lan.dhcpv6='disabled'
  uci -q set dhcp.lan.ra='disabled'
  uci -q set dhcp.lan.ndp='disabled'
  uci -q delete dhcp.lan.ra_flags
  uci commit dhcp
fi

# Firewall MASQUERADE on LAN zone for bypass routing compatibility
if [ "$ENABLE_LAN_MASQ" = "true" ]; then
  idx=0
  while uci -q get "firewall.@zone[$idx]" >/dev/null; do
    if [ "$(uci -q get "firewall.@zone[$idx].name")" = "lan" ]; then
      uci -q set "firewall.@zone[$idx].masq=1"
      uci -q set "firewall.@zone[$idx].mtu_fix=1"
      break
    fi
    idx=$((idx + 1))
  done
  uci commit firewall
fi

# Optional root password hash
if [ -n "$ROOT_HASH" ] && [ -f /etc/shadow ]; then
  awk -F: -v OFS=: -v hash="$ROOT_HASH" '$1=="root"{$2=hash}1' /etc/shadow > /etc/shadow.tmp
  mv /etc/shadow.tmp /etc/shadow
  chmod 600 /etc/shadow
fi

exit 0
EOF
} > files/etc/uci-defaults/99-bypass-custom

chmod 755 files/etc/uci-defaults/99-bypass-custom
echo "[03-customize] Generated files/etc/uci-defaults/99-bypass-custom (LAN_IP configured: $( [ -n "$LAN_IP" ] && echo yes || echo no ))."
