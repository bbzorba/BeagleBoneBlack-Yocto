#!/bin/sh
# Host tests: the LED programs write into a temporary folder instead of /sys/class/leds.
# Usage: test_leds.sh <folder with the programs> [runner, for example qemu-arm]
BIN=$1
RUN=${2:-}
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
fail=0

check() { # name, expected, got
    if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$2', got '$3'"; fail=1; fi
}
tree() { # LED names
    rm -rf "$T/leds"
    for n in "$@"; do
        mkdir -p "$T/leds/beaglebone:green:$n"
        : > "$T/leds/beaglebone:green:$n/brightness"
        : > "$T/leds/beaglebone:green:$n/trigger"
    done
}
led() { cat "$T/leds/beaglebone:green:$1/$2"; }
run() { prog=$1; shift; LED_BASE="$T/leds" $RUN "$BIN/$prog" "$@"; }

check hello "Hello World!" "$($RUN "$BIN/bbb-hello")"

tree usr0 usr1 usr2 usr3
for t in none timer heartbeat mmc0 default-on transient oneshot; do
    run bbb-led-control trigger "$t" >/dev/null
    check "trigger $t" "$t" "$(led usr3 trigger)"
done
run bbb-led-control brightness 1 >/dev/null
check "brightness 1 is text" "31" "$(od -An -tx1 "$T/leds/beaglebone:green:usr3/brightness" | tr -d ' \n')"
run bbb-led-control brightness 0 >/dev/null
check "brightness 0 is text" "30" "$(od -An -tx1 "$T/leds/beaglebone:green:usr3/brightness" | tr -d ' \n')"
run bbb-led-control brightness 7 >/dev/null; check "bad brightness fails" 1 $?
run bbb-led-control trigger nonsense >/dev/null; check "bad trigger fails" 1 $?
run bbb-led-control >/dev/null; check "no arguments fails" 1 $?
check "bad values write nothing" "0" "$(led usr3 brightness)"

out=$(run bbb-led-blink | tr '\n' ' ')
check "blink output" "LED turned ON LED turned OFF " "$out"
check "blink leaves LED off" "0" "$(led usr0 brightness)"

# mainline kernel names
tree heartbeat mmc0 usr2 usr3
run bbb-led-blink >/dev/null; check "blink with mainline names" "0" "$(led heartbeat brightness)"

tree usr2
run bbb-led-control brightness 1 >/dev/null 2>&1; check "missing LED fails" 1 $?
exit $fail
