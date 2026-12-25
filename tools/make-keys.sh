#!/bin/bash
# Creates the keys once: CA + release key (sign updates) and the SSH key of the user "admin". Never commit keys/.
set -e
umask 077
cd "$(dirname "$0")/.."
mkdir -p keys && cd keys
if [ ! -f ca.key.pem ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -keyout ca.key.pem -out ca.cert.pem -days 7300 -subj "/O=bbb-hardened/CN=update CA" \
        -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-384 -nodes -keyout release.key.pem -out release.csr -subj "/O=bbb-hardened/CN=release" 2>/dev/null
    openssl x509 -req -in release.csr -CA ca.cert.pem -CAkey ca.key.pem -CAcreateserial -days 3650 -out release.cert.pem \
        -extfile <(printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=emailProtection\n') 2>/dev/null
    rm -f release.csr
fi
[ -f admin ] || ssh-keygen -q -t ed25519 -N '' -C bbb-admin -f admin
ls -l
