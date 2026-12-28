#!/bin/bash
# Makes a certificate for the stand-in server (https://127.0.0.1) and the authority that signs it, for the tests only.
# The authority is then given to the simulator:  xcrun simctl keychain <device> add-root-cert <folder>/ca.pem
# Usage: tests/test_certs.sh out/tls        (the files live 30 days and are never committed)
set -euo pipefail
dir="$1"
mkdir -p "$dir"
cat > "$dir/ca.cnf" <<'CNF'
[req]
distinguished_name = dn
prompt = no
[dn]
CN = BookCi test authority
[v3_ca]
basicConstraints = critical,CA:TRUE
keyUsage = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
CNF
cat > "$dir/server.cnf" <<'CNF'
basicConstraints = CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = IP:127.0.0.1,DNS:localhost
CNF
openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 30 -keyout "$dir/ca.key" -out "$dir/ca.pem" \
  -config "$dir/ca.cnf" -extensions v3_ca 2>/dev/null
openssl req -new -newkey rsa:2048 -nodes -sha256 -keyout "$dir/server.key" -out "$dir/server.csr" -subj "/CN=127.0.0.1" 2>/dev/null
openssl x509 -req -in "$dir/server.csr" -CA "$dir/ca.pem" -CAkey "$dir/ca.key" -CAcreateserial -sha256 -days 30 \
  -extfile "$dir/server.cnf" -out "$dir/server.pem" 2>/dev/null
openssl verify -CAfile "$dir/ca.pem" "$dir/server.pem"
