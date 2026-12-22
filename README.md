# hp-battery-limit

Stops your HP laptop battery from sitting at 100% when it is always plugged in.

It keeps the battery between two levels you choose (default: 50% to 60%). When charging
stops, the charger keeps powering the laptop and the battery just rests. It is for HP
laptops whose BIOS has no charge limit setting.

## Supported laptops

| Laptop | Board | Status |
|---|---|---|
| Victus by HP Laptop 16-e0xxx | 88EC | Tested on real hardware |

Check your board with `cat /sys/class/dmi/id/board_name`. On any other board the program
installs but stays inactive, because the command it uses is not documented by HP.

It needs Debian or Ubuntu on a 64-bit Intel/AMD processor. It has been tested on Debian 13.
With Secure Boot on, you also have to enrol the DKMS signing key, or the module will not load.

## Install

Easiest, with the ready-made package:

    wget https://github.com/MSalman5230/hp-battery-limit/releases/download/v1.0.0/hp-battery-limit_1.0.0_all.deb
    sudo apt install ./hp-battery-limit_1.0.0_all.deb

Or from this repository:

    git clone https://github.com/MSalman5230/hp-battery-limit.git
    cd hp-battery-limit
    sudo ./install.sh

It starts right away and on every boot. After kernel updates it rebuilds itself.

## Use

    battery-limit                  show battery level and limit
    sudo battery-limit set 50 60   stop charging at 60%, start again at 50%
    sudo battery-limit off         charge to 100% (for example before travelling)
    sudo battery-limit on          use the limit again
    sudo battery-limit drain       run from the battery once until it is down to the limit

You can pick any range from 20 to 95 with at least 3 between the two numbers. The settings
are stored in `/etc/hp-battery-limit.conf`. The log is `journalctl -u hp-battery-limit`.

## Good to know

- The limit works while Linux is running. At shutdown, charging is set back to normal, so the
  battery can charge to 100% while the laptop is off.
- If the service stops or crashes, charging goes back to normal.
- `drain` uses the battery even though the charger is connected.

## Remove

    sudo apt remove hp-battery-limit     (use "purge" to delete the settings too)

## How it works

A small kernel module sends HP's own firmware command (WMI 0x2B) with one of three modes:
normal, stop charging, or force discharge. A service checks the battery level every 15
seconds and picks the mode. `tests/run.sh` tests that logic without any hardware.

License: GPL-2.0
