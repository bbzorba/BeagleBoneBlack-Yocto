#!/bin/bash
# bitbake in a clean environment as a normal user, memory limited: tools/bb.sh <bitbake arguments>
D=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$D/build/conf"
cp -u "$D"/conf/*.conf "$D/build/conf/"
exec env -i HOME="$HOME" USER="$USER" TERM=xterm LANG=C.UTF-8 XDG_RUNTIME_DIR="/run/user/$(id -u)" \
  PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
  bash -c 'cd "$0" && export BITBAKEDIR="$0/sources/bitbake" && . sources/openembedded-core/oe-init-build-env build >/dev/null && if [ -x ~/.local/bin/safe-build ]; then exec ~/.local/bin/safe-build -m 11 bitbake "$@"; else exec bitbake "$@"; fi' "$D" "$@"
