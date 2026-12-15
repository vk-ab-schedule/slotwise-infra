#!/bin/bash
set -eu
cd /run/slotwise-recovery
for path in /etc/ssh/sshd_config.d/00-00-slotwise.conf /etc/slotwise.nft /etc/systemd/system/slotwise-firewall.service; do
    if test -f ".$path"; then
        cp -p ".$path" "$path"
    else
        rm -f "$path"
    fi
done
if test -f /etc/slotwise.nft; then
    nft -f /etc/slotwise.nft
else
    nft delete table inet slotwise || true
fi
systemctl daemon-reload
sshd -t
systemctl reload ssh
