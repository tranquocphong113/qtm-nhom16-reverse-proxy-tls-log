#!/usr/bin/env bash
# Generate Internal Root CA and SAN TLS certificate for LAB domains.
# Output keys are restricted with chmod 600 and MUST NEVER be committed to Git.
set -euo pipefail

OUT_DIR="${1:-/etc/nginx/ssl}"
mkdir -p "$OUT_DIR"

echo "[1/3] Generating Internal Root CA..."
openssl req -x509 -newkey rsa:4096 -sha256 -days 365 -nodes \
  -keyout "$OUT_DIR/ca.key" \
  -out "$OUT_DIR/ca.crt" \
  -subj "/C=VN/ST=HCMC/O=UTH-QTM-Nhom16/CN=Nhom16-Internal-CA"

echo "[2/3] Generating Server CSR & SAN config..."
cat > "$OUT_DIR/san.cnf" <<'EOF'
[req]
default_bits = 2048
prompt = no
default_md = sha256
req_extensions = req_ext
distinguished_name = dn

[dn]
C = VN
ST = HCMC
O = UTH-QTM-Nhom16
CN = app1.lab.local

[req_ext]
subjectAltName = @alt_names

[alt_names]
DNS.1 = app1.lab.local
DNS.2 = app2.lab.local
DNS.3 = logs.lab.local
EOF

openssl req -new -newkey rsa:2048 -nodes \
  -keyout "$OUT_DIR/lab.key" \
  -out "$OUT_DIR/lab.csr" \
  -config "$OUT_DIR/san.cnf"

echo "[3/3] Signing Server Certificate with Internal CA..."
openssl x509 -req -in "$OUT_DIR/lab.csr" \
  -CA "$OUT_DIR/ca.crt" -CAkey "$OUT_DIR/ca.key" -CAcreateserial \
  -out "$OUT_DIR/lab.crt" -days 180 -sha256 \
  -extfile "$OUT_DIR/san.cnf" -extensions req_ext

chmod 600 "$OUT_DIR/ca.key" "$OUT_DIR/lab.key"
chmod 644 "$OUT_DIR/ca.crt" "$OUT_DIR/lab.crt"
rm -f "$OUT_DIR/lab.csr" "$OUT_DIR/san.cnf"

echo "Done. Copy $OUT_DIR/ca.crt to client-01 Trusted Root CA. Keep *.key private!"
