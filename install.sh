#!/bin/sh
# Build and install in one step: sudo ./install.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Please run: sudo ./install.sh"; exit 1; }
cd "$(dirname "$0")"
./build-deb.sh
cp "dist/hp-battery-limit_$(cat VERSION)_all.deb" /tmp/hp-battery-limit.deb   # apt needs a world-readable path
apt-get install -y --reinstall /tmp/hp-battery-limit.deb; rm -f /tmp/hp-battery-limit.deb
sleep 3   # give the service a moment to start
battery-limit
