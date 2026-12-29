#!/bin/sh
# deploy.sh <ssh-Aufruf ...>: Entwurf ohne Paketbau auf ein Testgeraet spielen
cd "$(dirname "$0")/.." || exit 1
tar c --owner=0 --group=0 --exclude ./etc/config/shoutbox -C files . | "$@" 'tar x -C /' || exit 1
[ "$("$@" 'ls /etc/config/shoutbox 2>/dev/null')" ] || "$@" 'cat > /etc/config/shoutbox' < files/etc/config/shoutbox
tar c --owner=0 --group=0 -C luasrc . | "$@" 'tar x -C /; . /lib/functions.sh
	group_exists shoutbox || group_add shoutbox 818; user_exists shoutbox || user_add shoutbox 818 818
	group_add_user dialout shoutbox; killall -HUP ubusd; grep -E "shoutbox|dialout" /etc/group'
