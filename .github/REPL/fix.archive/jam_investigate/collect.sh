#!/usr/bin/env bash
# collect.sh HOST [SINCE] -- ssh-traffic snapshot of an island gateway (read-only)
H=$1; S=${2:-"3 hours ago"}
timeout 120 ssh -o ConnectTimeout=15 "$H" SINCE="'$S'" bash -s <<'R'
export LC_ALL=C
echo "## host $(hostname) $(date -u +%FT%TZ) up: $(uptime)"
U=$(systemctl list-units --type=service --no-legend | awk '/ssh/{print $1}' | tr '\n' ' ')
echo "## ssh units: $U"
J(){ sudo -n journalctl --no-pager -o short-iso --since "$SINCE" "$@" 2>/dev/null; }
J -u ssh -u sshd > /tmp/jam.sshd.log
echo "## sshd lines: $(wc -l </tmp/jam.sshd.log)"
echo "## Accepted per 10min"; grep Accepted /tmp/jam.sshd.log | awk '{print substr($1,12,4)"0"}' | sort | uniq -c
echo "## Accepted by src"; grep Accepted /tmp/jam.sshd.log | awk '{for(i=1;i<=NF;i++) if($i=="from") print $(i+1)}' | sort | uniq -c | sort -rn | head -15
echo "## error classes"; grep -oE 'beyond MaxStartups|drop connection #[0-9]+|Timeout before authentication|Connection reset|Broken pipe|error: [a-z_ ]+|fatal: [A-Za-z ]+|Disconnected from|Connection closed|exceeded MaxSessions|no more sessions|open failed|Received disconnect' /tmp/jam.sshd.log | sed 's/#[0-9]*/#N/' | sort | uniq -c | sort -rn | head -20
echo "## MaxStartups/err per 10min"; grep -E 'MaxStartups|Timeout before|exceeded MaxSessions' /tmp/jam.sshd.log | awk '{print substr($1,12,4)"0"}' | sort | uniq -c
echo "## sea-tunnel journal"; J -u sea-tunnel | tail -30
echo "## room-dispatch errors"; J -u room-dispatch | grep -ciE 'timeout|error|fail'
echo "## kernel tcp counters"; nstat -az 2>/dev/null | grep -E 'ListenOverflows|ListenDrops|TCPTimeouts|TCPAbortOnTimeout|TCPRetransFail|TCPBacklogDrop' 
echo "## established 22/2200 now: $(ss -Htn state established '( sport = :22 or sport = :2200 )' | wc -l); sshd procs: $(pgrep -c sshd)"
echo "## sockets to/from sea (send-q recv-q)"; SEA=$(getent hosts sea | awk '{print $1}'); [ -z "$SEA" ] && SEA=$(ssh -G sea | awk '/^hostname/{print $2}'); echo sea=$SEA
ss -Htnpi state established "( dst $SEA )" | head -20
echo "## outbound ssh/rsync/scp procs (etime args)"; ps -eo pid,etime,args | grep -E '(^| )(/usr/bin/)?(ssh|scp|rsync|sftp)( |$)|dev-rsync|rsync' | grep -v grep | cut -c1-220 | head -40
echo "## sshd children by user"; ps -eo user,args | grep 'sshd:' | grep -v grep | awk '{print $1}' | sort | uniq -c
echo "## ssh ControlMaster sockets"; ls /tmp/ssh-* ~/.ssh/cm* ~/.ssh/sockets 2>/dev/null | wc -l
echo "## sshd_config effective"; sudo -n sshd -T 2>/dev/null | grep -Ei '^(maxstartups|maxsessions|clientalive|tcpkeepalive|allowtcpforwarding|gatewayports|usedns)'
echo "## nic bytes"; cat /proc/net/dev | awk 'NR>2{print $1,$2,$10}'
R
