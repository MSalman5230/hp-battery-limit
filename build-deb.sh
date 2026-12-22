#!/bin/sh
# Build the .deb package. Needs only dpkg-deb (part of every Debian/Ubuntu).
set -eu
cd "$(dirname "$0")"
V=$(cat VERSION); N=hp-battery-limit; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; chmod 755 "$T"
S=$T/usr/src/$N-$V
install -d "$S" "$T/usr/bin" "$T/usr/lib/systemd/system" "$T/usr/share/doc/$N" "$T/DEBIAN" dist
install -m644 module/hp_charge_ctl.c module/Makefile "$S/"
sed "s/@VERSION@/$V/" module/dkms.conf.in > "$S/dkms.conf"; chmod 644 "$S/dkms.conf"
install -m755 battery-limit "$T/usr/bin/"
install -m644 $N.service "$T/usr/lib/systemd/system/"
install -m644 README.md LICENSE "$T/usr/share/doc/$N/"
cat > "$T/DEBIAN/control" <<C
Package: $N
Version: $V
Architecture: all
Section: admin
Priority: optional
Maintainer: $N project <noreply@example.invalid>
Depends: dkms, kmod, systemd, linux-headers-amd64 | linux-headers-generic
Description: battery charge limit for HP laptops without a BIOS setting
 Keeps the battery between two charge levels (default 50-60%) while the
 charger keeps powering the laptop. Tested on: HP Victus 16-e0xxx (board 88EC).
C
cat > "$T/DEBIAN/postinst" <<P
#!/bin/sh
set -e
if [ "\$1" = configure ]; then
    /usr/lib/dkms/common.postinst $N $V "" "" "\${2:-}"
    battery-limit init
    systemctl daemon-reload || true
    systemctl enable $N.service || true
    if battery-limit supported; then systemctl restart $N.service || true
    else echo "$N: this laptop (board \$(cat /sys/class/dmi/id/board_name 2>/dev/null)) is not supported or the module could not load; the service stays inactive." >&2; fi
fi
P
cat > "$T/DEBIAN/prerm" <<P
#!/bin/sh
set -e
systemctl stop $N.service || true
[ "\$1" = upgrade ] || systemctl disable $N.service || true
modprobe -qr hp_charge_ctl || true
if [ -n "\$(dkms status -m $N -v $V)" ]; then dkms remove -m $N -v $V --all; fi
P
cat > "$T/DEBIAN/postrm" <<P
#!/bin/sh
set -e
[ "\$1" != purge ] || rm -f /etc/hp-battery-limit.conf
systemctl daemon-reload || true
P
chmod 755 "$T/DEBIAN/postinst" "$T/DEBIAN/prerm" "$T/DEBIAN/postrm"
dpkg-deb --root-owner-group --build "$T" "dist/${N}_${V}_all.deb"
