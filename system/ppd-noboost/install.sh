#!/bin/sh
# Run as root (pkexec sh install.sh). Installs the boost-off service and the polkit rule that lets
# users in wheel switch it without a password.
set -e
cd "$(dirname "$(readlink -f "$0")")"
install -m755 ppd-noboost /usr/local/bin/ppd-noboost
install -m644 ppd-noboost.service /etc/systemd/system/ppd-noboost.service
install -m644 50-ppd-noboost.rules /etc/polkit-1/rules.d/50-ppd-noboost.rules
systemctl daemon-reload
systemctl reenable ppd-noboost.service
systemctl restart ppd-noboost.service
sleep 1
echo "system-wide boost switch: $(cat /sys/devices/system/cpu/cpufreq/boost) (should be 1)"
echo "boost per core: $(cat /sys/devices/system/cpu/cpufreq/policy*/boost | sort | uniq -c | tr -s ' ')"
