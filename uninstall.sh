#!/usr/bin/env bash
# uninstall.sh — remove docker-firewall
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BOLD='\033[1m'; RESET='\033[0m'
ok()   { echo -e "${GREEN}✓${RESET} $*"; }
warn() { echo -e "${YELLOW}⚠${RESET} $*"; }

[[ $EUID -ne 0 ]] && { echo -e "${RED}✗ Must be run as root${RESET}"; exit 1; }

echo -e "\n${BOLD}Uninstalling docker-firewall...${RESET}\n"

# Stop and disable services
for svc in docker-firewall.service docker-firewall-watch.service; do
  if systemctl is-enabled "$svc" &>/dev/null; then
    systemctl stop "$svc" 2>/dev/null || true
    systemctl disable "$svc" 2>/dev/null || true
    ok "Disabled: $svc"
  fi
done

# Flush DOCKER-USER rules we added (keep chain, just remove our rules)
if iptables -n -L DOCKER-USER &>/dev/null; then
  warn "Flushing DOCKER-USER rules — Docker will re-populate on next restart"
  iptables -F DOCKER-USER 2>/dev/null || true
  iptables -A DOCKER-USER -j RETURN 2>/dev/null || true
fi
if command -v ip6tables &>/dev/null; then
  ip6tables -F DOCKER-USER 2>/dev/null || true
  ip6tables -A DOCKER-USER -j RETURN 2>/dev/null || true
fi

# Remove files
rm -f /usr/local/bin/docker-fw /usr/local/bin/docker-fw-watch
rm -f /etc/systemd/system/docker-firewall.service
rm -f /etc/systemd/system/docker-firewall-watch.service
systemctl daemon-reload

# Optionally remove config
read -rp "Remove /etc/docker-firewall (rules.conf will be deleted)? [y/N] " answer
if [[ "${answer,,}" == "y" ]]; then
  rm -rf /etc/docker-firewall
  ok "Removed /etc/docker-firewall"
else
  warn "Kept /etc/docker-firewall — rules.conf preserved"
fi

echo -e "\n${GREEN}docker-firewall uninstalled.${RESET}\n"
