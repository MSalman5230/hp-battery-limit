#!/bin/sh
# Tests the charge logic against a fake laptop (no hardware, no root needed).
cd "$(dirname "$0")/.." || exit 1
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT; export BATTERY_LIMIT_ROOT=$R
B=$R/sys/class/power_supply/BAT0; M=$R/sys/kernel/hp_charge_ctl/mode; F=0; N=0
mkdir -p "$B" "$R/etc" "$(dirname "$M")"; echo Full > "$B/status"; echo auto > "$M"
t() { N=$((N+1)); echo "$2" > "$B/capacity"; [ -z "$4" ] || echo "$4" > "$M"; ./battery-limit tick >/dev/null 2>&1; g=$(cut -d' ' -f1 "$M"); [ "$g" = "$3" ] || { F=1; echo "FAIL $1: at $2% expected $3, got $g"; }; }
c() { N=$((N+1)); w=$1; shift; ./battery-limit "$@" >/dev/null 2>&1; r=$?; { [ $w = ok ] && [ $r = 0 ]; } || { [ $w = no ] && [ $r != 0 ]; } || { F=1; echo "FAIL battery-limit $*: expected $w, exit $r"; }; }
./battery-limit init
t 'above limit stops'            94 inhibit
t 'stays stopped in between'     55 inhibit
t 'one above start stays'        51 inhibit
t 'start level charges'          50 auto
t 'keeps charging in between'    59 charging 'charging rc=0x0'
t 'limit reached stops'          60 inhibit  'charging rc=0x0'
t 'firmware forgot the setting'  58 inhibit  auto
t 'unplugged is left alone'      57 discharge 'discharge rc=0x0'
echo inhibit > "$M"; echo 70 > "$B/capacity"; c ok drain
t 'drain uses battery'           70 discharge
t 'drain continues'              61 discharge
t 'drain ends at limit'          60 inhibit
t 'drain does not restart'       65 inhibit
c no drain x y; echo 60 > "$B/capacity"; c no drain
c ok set 70 80
t 'new limit used'               70 auto
t 'new limit stops'              80 inhibit
echo 90 > "$B/capacity"; c ok drain; t 'drain on' 90 discharge; c ok drain stop; t 'drain cancelled' 90 inhibit
c ok off; t 'off charges normally' 85 auto; c no drain; c ok on; t 'on again' 85 inhibit
for a in '60 50' '50 51' '10 60' '50 99' 'a b' '50' '50 60;x' '-5 60' '050 60'; do c no set $a; done
t 'bad set kept old limit'       79 inhibit
printf 'ENABLED=yes\nSTART=garbage\nSTOP=\n' > "$R/etc/hp-battery-limit.conf"
t 'broken config uses 50-60'     60 inhibit
t 'broken config charges low'    50 auto
echo > "$B/capacity"; echo inhibit > "$M"; N=$((N+1)); ./battery-limit tick >/dev/null 2>&1; [ "$(cat "$M")" = auto ] || { F=1; echo 'FAIL unreadable level must fall back to normal charging'; }
c ok status; c no nonsense
[ $F = 0 ] && echo "all $N checks passed"; exit $F
