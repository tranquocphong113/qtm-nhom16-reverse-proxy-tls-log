#!/usr/bin/env bash
# Safe Nginx deployment with automatic backup, syntax guardrail (nginx -t), and rollback.
# Usage: sudo bash scripts/deploy_nginx.sh <path-to-site-conf>
set -euo pipefail

SRC_CONF="${1:-}"
TARGET_CONF="/etc/nginx/sites-available/lab-services.conf"
BACKUP_DIR="/var/backups/nginx/$(date +%Y%m%d-%H%M%S)"
LOG_FILE="/var/log/nginx-deploy.log"

log() {
  echo "[$(date -Iseconds)] $*" | tee -a "$LOG_FILE"
}

if [[ -z "$SRC_CONF" || ! -f "$SRC_CONF" ]]; then
  echo "Usage: sudo bash $0 <path-to-site-conf>"
  exit 1
fi

mkdir -p "$BACKUP_DIR"
if [[ -f "$TARGET_CONF" ]]; then
  cp -a "$TARGET_CONF" "$BACKUP_DIR/lab-services.conf"
  log "Backed up current config to $BACKUP_DIR/lab-services.conf"
fi

rollback() {
  log "ERROR: Validation or reload failed. Rolling back..."
  if [[ -f "$BACKUP_DIR/lab-services.conf" ]]; then
    cp -a "$BACKUP_DIR/lab-services.conf" "$TARGET_CONF"
    nginx -t && systemctl reload nginx
    log "Rollback completed successfully."
  else
    log "No previous backup existed to restore."
  fi
  exit 1
}

cp "$SRC_CONF" "$TARGET_CONF"
ln -sfn "$TARGET_CONF" /etc/nginx/sites-enabled/lab-services.conf

log "Testing Nginx configuration..."
if ! nginx -t; then
  rollback
fi

log "Reloading Nginx..."
if ! systemctl reload nginx; then
  rollback
fi

log "Deployment succeeded."
