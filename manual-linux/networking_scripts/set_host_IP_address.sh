#!/usr/bin/env bash
# Give the PC network card that is wired to the board the address 192.168.7.1 and ping the board.
#   set_host_IP_address.sh [interface]        (default eno1; DRY_RUN=1 only prints)
set -euo pipefail

BBB_ETH_IP="${BBB_ETH_IP:-192.168.7.2}"
HOST_ETH_IP="${HOST_ETH_IP:-192.168.7.1}"
bbb_eth="${1:-eno1}"

run() {
    if [[ -n "${DRY_RUN:-}" ]]; then echo "+ $*"; return 0; fi
    if [[ ${EUID} -eq 0 ]]; then "$@"; else sudo "$@"; fi
}

run ip addr replace "$HOST_ETH_IP/24" dev "$bbb_eth"
run ip link set "$bbb_eth" up
echo "Set $HOST_ETH_IP/24 on $bbb_eth"

echo "Pinging BBB at $BBB_ETH_IP ..."
if [[ -n "${DRY_RUN:-}" ]]; then
    echo "+ ping -c 4 $BBB_ETH_IP"
elif ping -c 4 "$BBB_ETH_IP"; then
    echo "BBB reachable!"
else
    echo "No reply from BBB (may not be booted yet)"
fi
