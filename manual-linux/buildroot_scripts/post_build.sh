#!/bin/sh
# Buildroot post-build step. $1 is the target root file system.
set -eu
target=$1
umask 077

# the SSH key of the owner, never stored in git
mkdir -p "$target/root/.ssh"
cp "$PUBKEY" "$target/root/.ssh/authorized_keys"
chmod 700 "$target/root" "$target/root/.ssh"
chmod 600 "$target/root/.ssh/authorized_keys"

# no default password: "*" allows key login only
hash='*'
if [ -s "${ROOT_HASH_FILE:-}" ]; then
    hash=$(head -n1 "$ROOT_HASH_FILE")
fi
awk -F: -v OFS=: -v h="$hash" '$1 == "root" { $2 = h } { print }' "$target/etc/shadow" > "$target/etc/shadow.new"
cat "$target/etc/shadow.new" > "$target/etc/shadow"
rm "$target/etc/shadow.new"
