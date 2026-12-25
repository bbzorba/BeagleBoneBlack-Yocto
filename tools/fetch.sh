#!/bin/bash
# Gets exactly the tested versions of the Yocto sources.
set -e
cd "$(dirname "$0")/.." && mkdir -p sources && cd sources
get() {
    [ -d "$1/.git" ] || git init -q "$1"
    [ "$(git -C "$1" rev-parse -q --verify HEAD 2>/dev/null)" = "$3" ] && return
    git -C "$1" fetch -q --depth 1 "$2" "$3" && git -C "$1" checkout -q FETCH_HEAD
    echo "$1 $3"
}
get openembedded-core https://github.com/openembedded/openembedded-core 5d1aa5c806c061a2994f4decb59016610f093213
get bitbake https://github.com/openembedded/bitbake acfe02fa38b5da9e6a36c6cedcf91d4fcbefbfbd
get meta-yocto https://git.yoctoproject.org/meta-yocto 24c24cef5d1523fefe43a3e3d34667b37ae551f3
get meta-rauc https://github.com/rauc/meta-rauc.git 38da0e5866a953e664001ba90b5edad68d68cd5d
get meta-openembedded https://github.com/openembedded/meta-openembedded 6bf0d8ad57b33950bab4c7f6c037e1ccb6f6e2eb
