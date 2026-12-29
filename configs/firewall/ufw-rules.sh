#!/usr/bin/env bash
# Firewall segmentation rules (UFW) — Nhom 16
# Usage: sudo bash ufw-rules.sh <proxy|backend1|backend2|log>
set -euo pipefail

ROLE="${1:-}"
PROXY_IP="192.168.56.10"
LAB_SUBNET="192.168.56.0/24"

if [[ -z "$ROLE" ]]; then
  echo "Usage: sudo bash $0 <proxy|backend1|backend2|log>"
  exit 1
fi

ufw --force reset
ufw default deny incoming
ufw default allow outgoing
ufw allow from "$LAB_SUBNET" to any port 22 proto tcp comment "SSH LAB"

case "$ROLE" in
  proxy)
    ufw allow from "$LAB_SUBNET" to any port 80 proto tcp comment "HTTP redirect"
    ufw allow from "$LAB_SUBNET" to any port 443 proto tcp comment "HTTPS reverse proxy"
    ;;
  backend1)
    ufw allow from "$PROXY_IP" to any port 8081 proto tcp comment "app1 ONLY from proxy-01"
    ;;
  backend2)
    ufw allow from "$PROXY_IP" to any port 8081 proto tcp comment "app1 failover ONLY from proxy-01"
    ufw allow from "$PROXY_IP" to any port 8082 proto tcp comment "app2 ONLY from proxy-01"
    ;;
  log)
    ufw allow from "$LAB_SUBNET" to any port 3000 proto tcp comment "Grafana UI"
    ufw allow from "$LAB_SUBNET" to any port 3100 proto tcp comment "Loki ingest"
    ufw allow from "$LAB_SUBNET" to any port 514 proto tcp comment "Rsyslog TCP"
    ;;
  *)
    echo "Unknown role: $ROLE"
    exit 1
    ;;
esac

ufw --force enable
ufw status verbose
