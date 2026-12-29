#!/usr/bin/env bash
# Automated verification script for QTM Nhom 16 (run from client-01)
set -u

PASS=0
FAIL=0

check() {
  local name="$1"
  local cond="$2"
  if eval "$cond"; then
    echo "[PASS] $name"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] $name"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== QTM Nhom 16 Automated Verification ($(date -Iseconds)) ==="

# TC01: Multi-service HTTPS routing + X-Request-ID
check "TC01a HTTPS app1.lab.local returns 200" \
  '[[ "$(curl -s -o /dev/null -w "%{http_code}" https://app1.lab.local)" == "200" ]]'
check "TC01b HTTPS app2.lab.local returns 200" \
  '[[ "$(curl -s -o /dev/null -w "%{http_code}" https://app2.lab.local)" == "200" ]]'
check "TC01c X-Request-ID header present" \
  'curl -sI https://app1.lab.local | grep -qi "^x-request-id:"'

# TC02: Direct backend access blocked by firewall
check "TC02 Direct access to backend-01:8081 is blocked" \
  '! curl -s --max-time 3 http://192.168.56.11:8081 >/dev/null 2>&1'

# TC03: HTTP -> HTTPS redirect
check "TC03 HTTP app1.lab.local redirects 301 to HTTPS" \
  'curl -sI http://app1.lab.local | grep -qiE "^HTTP/.* 301" && curl -sI http://app1.lab.local | grep -qi "location: https://app1.lab.local"'

# TC04: Security headers & hidden server version
check "TC04a HSTS header present" \
  'curl -sI https://app1.lab.local | grep -qi "^strict-transport-security:"'
check "TC04b Nginx version hidden" \
  '! curl -sI https://app1.lab.local | grep -qiE "^server: nginx/[0-9]"'

echo "=== Summary: PASS=$PASS | FAIL=$FAIL ==="
[[ "$FAIL" -eq 0 ]]
