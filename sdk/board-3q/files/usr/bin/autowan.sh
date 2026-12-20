#!/bin/sh
# autowan.sh - automatic WAN/LAN role selection for the 3Q P1-T01.
#
# The two external RJ45 jacks are AR8229 switch ports 1 and 2 (identical
# from the outside).  VLAN 1 is the WAN (eth0.1), VLAN 2 is the LAN
# (eth0.2 / br-lan).  Ports 3..5 stay in VLAN 2 permanently.
#
# Whichever external port has an upstream DHCP/PPPoE server is assigned
# to VLAN 1.  If there is no upstream on either port, the linked port
# (if exactly one is linked) is kept in the LAN so the box can still be
# managed, and the unlinked port is left as the WAN placeholder.
#
# Settings in /etc/config/autowan: enabled (0 turns AutoWAN off and the
# jacks keep the roles in the network config), wan_port (1 or 2 pins the
# WAN jack and disables probing), reprobe_interval (seconds between
# re-probes while no upstream is found, default 600, 0 = never).

LAN_EXTRA="3 4 5"
WANPORT_FILE=/tmp/autowan.wanport

log() {
	logger -t autowan "$*"
}

# Print "l1 l2": link state (1=up, 0=down) of switch ports 1 and 2.
links() {
	swconfig dev switch0 show 2>/dev/null | awk '
		/^Port [0-9]+:/ {
			p = $2
			sub(":", "", p)
			next
		}
		/link:/ {
			up = ($0 ~ /link:up/) ? 1 : 0
			if (p == "1") l1 = up
			else if (p == "2") l2 = up
		}
		END { printf "%d %d\n", l1, l2 }
	'
}

wan_port_from_vlan() {
	swconfig dev switch0 vlan 1 get ports 2>/dev/null | awk '
		{ for (i = 1; i <= NF; i++) if ($i == "1" || $i == "2") { print $i; exit } }'
}

wan_port_current() {
	local p
	if [ -f "$WANPORT_FILE" ]; then
		p=$(cat "$WANPORT_FILE" 2>/dev/null)
		case "$p" in
			1|2) echo "$p"; return ;;
		esac
	fi
	p=$(wan_port_from_vlan)
	[ -z "$p" ] && p=1
	echo "$p"
}

# set_role <wan_port>: assign port to VLAN 1 (WAN), the other to VLAN 2 (LAN).
# Returns 0 if the hardware role was changed, 1 if it already matched.
set_role() {
	local wanp lanp cur v1 v2 sec
	wanp=$1
	if [ "$wanp" = "2" ]; then
		lanp=1
	else
		lanp=2
	fi

	cur=$(wan_port_from_vlan)
	[ -z "$cur" ] && cur=$(wan_port_current)

	if [ "$cur" = "$wanp" ]; then
		echo "$wanp" > "$WANPORT_FILE"
		return 1
	fi

	v1="$wanp 0t"
	v2="$lanp $LAN_EXTRA 0t"

	# If the switch refuses, keep the old role everywhere: persisting a
	# role the hardware does not have would strand the box on reboot.
	swconfig dev switch0 vlan 1 set ports "$v1" || return 2
	swconfig dev switch0 vlan 2 set ports "$v2" || return 2
	swconfig dev switch0 set apply 1 || return 2
	swconfig dev switch0 set flush_arl_table 1
	if [ "$(wan_port_from_vlan)" != "$wanp" ]; then
		log "switch did not take WAN=port$wanp, keeping the old role"
		return 2
	fi

	# Persist the new role in UCI so a reboot / network reload keeps it,
	# but only write flash when the stored value actually changes.
	local dirty=0
	for sec in $(uci show network 2>/dev/null | sed -n "s/^network\.\(@switch_vlan\[[0-9]*\]\)\.vlan='1'$/\1/p"); do
		if [ "$(uci -q get "network.$sec.ports")" != "$v1" ]; then
			uci set "network.$sec.ports=$v1"
			dirty=1
		fi
	done
	for sec in $(uci show network 2>/dev/null | sed -n "s/^network\.\(@switch_vlan\[[0-9]*\]\)\.vlan='2'$/\1/p"); do
		if [ "$(uci -q get "network.$sec.ports")" != "$v2" ]; then
			uci set "network.$sec.ports=$v2"
			dirty=1
		fi
	done
	[ "$dirty" = 1 ] && uci commit network

	echo "$wanp" > "$WANPORT_FILE"
	log "role changed: WAN=port$wanp LAN=port$lanp"
	return 0
}

wan_up() {
	ifstatus wan 2>/dev/null | grep -q '"up": true'
}

wan_timeout() {
	case "$(uci -q get network.wan.proto)" in
		pppoe|ppp|pppoa|l2tp|gre|pptp|3g|qmi|mbim|ncm)
			echo 25
			;;
		*)
			echo 6
			;;
	esac
}

restart_wan() {
	ubus call network.interface.wan down >/dev/null 2>&1
	ubus call network.interface.wan up >/dev/null 2>&1
}

# Check whether the current WAN gateway still answers.  Only used for
# Ethernet DHCP/static WAN; PPPoE and WWAN modems manage their own link.
wan_reachable() {
	local proto gw
	proto=$(uci -q get network.wan.proto)
	case "$proto" in
		dhcp|static) ;;
		*) return 0 ;;
	esac
	# the gateway of the wired WAN itself, never the first default route:
	# while failover is active that route points over cellular, and
	# pinging it would prove nothing about the wired uplink
	gw=$(ip -4 route show default dev eth0.1 2>/dev/null | awk '
		/default/ { for (i = 1; i <= NF; i++) if ($i == "via") { print $(i + 1); exit } }')
	if [ -z "$gw" ]; then
		# A static WAN is "up" the moment it is configured, jack or no
		# jack.  Without a gateway to prove, it is unprobeable: never
		# declare success, or the only linked PC jack gets moved to
		# the WAN side and management is stranded on Wi-Fi.
		[ "$proto" = static ] && return 1
		return 0
	fi
	ip neigh del "$gw" dev eth0.1 2>/dev/null
	ping -c 1 -W 1 -I eth0.1 "$gw" >/dev/null 2>&1 && return 0
	ip neigh show "$gw" dev eth0.1 2>/dev/null | grep -q 'REACHABLE' && return 0
	return 1
}

# probe_wan_port <port> <timeout>: make port the WAN port, restart DHCP,
# and wait until the interface reports up.  Returns 0 on success.
probe_wan_port() {
	local port timeout pl l1 l2 i
	port=$1
	timeout=$2
	set_role "$port" >/dev/null

	# Do not waste the timeout if the candidate jack has no link.
	set -- $(links)
	l1=$1
	l2=$2
	if [ "$port" = "1" ]; then
		pl=$l1
	else
		pl=$l2
	fi
	if [ "$pl" != "1" ]; then
		return 1
	fi

	if [ "$(uci -q get network.wan.proto)" = static ] && \
	   [ -z "$(uci -q get network.wan.gateway)" ]; then
		log "static WAN without a gateway cannot be probed; pin the WAN jack in /etc/config/autowan"
		return 1
	fi
	restart_wan
	sleep 1
	i=0
	while [ "$i" -lt "$timeout" ]; do
		if wan_up && wan_reachable; then
			return 0
		fi
		sleep 1
		i=$((i + 1))
	done
	return 1
}

fallback_no_upstream() {
	local l1 l2 want
	set -- $(links)
	l1=$1
	l2=$2
	want=1
	if [ "$l1" = "1" ] && [ "$l2" = "0" ]; then
		# Only port 1 linked: keep it as LAN, port 2 is the WAN placeholder.
		want=2
	elif [ "$l2" = "1" ] && [ "$l1" = "0" ]; then
		# Only port 2 linked: keep it as LAN, port 1 is the WAN placeholder.
		want=1
	fi
	set_role "$want" >/dev/null
	restart_wan
	log "no upstream; fallback WAN=port$want LAN=port$((3 - want))"
}

# Wait for switch and netifd to be ready.
sleep 2

# Disabled/pinned: set the role once, then sleep.  Exiting here made
# procd respawn this script every few seconds, each run restarting
# the WAN interface -- a pinned jack flapped forever.  A settings
# change restarts the service via the reload trigger in init.d.
if [ "$(uci -q get autowan.main.enabled)" = 0 ]; then
	log "AutoWAN disabled in /etc/config/autowan, jacks keep their configured roles"
	while true; do sleep 3600; done
fi
pinned=$(uci -q get autowan.main.wan_port)
case "$pinned" in
1|2)
	if set_role "$pinned" >/dev/null; then
		restart_wan
	fi
	log "WAN jack pinned to port$pinned, probing disabled"
	while true; do sleep 3600; done
	;;
esac
reprobe_interval=$(uci -q get autowan.main.reprobe_interval)
case "$reprobe_interval" in ''|*[!0-9]*) reprobe_interval=600 ;; esac
last_probe=$(cut -d. -f1 /proc/uptime)

state=IDLE
need_probe=1
check_tick=0
fail_count=0

set -- $(links)
prev_l1=$1
prev_l2=$2

while true; do
	sleep 2

	set -- $(links)
	l1=$1
	l2=$2

	wanp=$(wan_port_current)
	if [ "$wanp" = "1" ]; then
		wpl=$l1
		opl=$l2
		oth=2
	else
		wpl=$l2
		opl=$l1
		oth=1
	fi

	changed=0
	if [ "$l1" != "$prev_l1" ] || [ "$l2" != "$prev_l2" ]; then
		changed=1
	fi

	up=0
	if wan_up; then
		up=1
	fi

	if [ "$up" = "1" ] && [ "$wpl" = "1" ]; then
		if [ "$state" != "ON" ]; then
			state=ON
			need_probe=0
			fail_count=0
			check_tick=0
			log "upstream up on WAN=port$wanp"
		else
			check_tick=$((check_tick + 1))
			if [ "$check_tick" -ge 5 ]; then
				check_tick=0
				if wan_reachable; then
					fail_count=0
				else
					fail_count=$((fail_count + 1))
					if [ "$fail_count" -ge 2 ]; then
						log "upstream unreachable x$fail_count; re-probing"
						state=IDLE
						need_probe=1
						fail_count=0
					fi
				fi
			fi
		fi
	else
		if [ "$state" = "ON" ]; then
			log "WAN link/down detected; probing"
			state=IDLE
			need_probe=1
			fail_count=0
		fi
		if [ "$changed" = "1" ] && [ "$state" = "IDLE" ]; then
			need_probe=1
		fi
	fi

	prev_l1=$l1
	prev_l2=$l2

	# An upstream that appears without a link change (its router was
	# rebooting, say) is found by a slow re-probe.  It briefly moves
	# the linked jack to WAN, so it is minutes apart, not seconds.
	if [ "$state" = "IDLE" ] && [ "$need_probe" = "0" ] && [ "$reprobe_interval" != 0 ]; then
		now=$(cut -d. -f1 /proc/uptime)
		if [ $((now - last_probe)) -ge "$reprobe_interval" ]; then
			log "no upstream for ${reprobe_interval}s, re-probing"
			need_probe=1
		fi
	fi

	if [ "$need_probe" = "1" ]; then
		need_probe=0
		state=IDLE
		last_probe=$(cut -d. -f1 /proc/uptime)

		wanp=$(wan_port_current)
		if [ "$wanp" = "1" ]; then
			wpl=$l1
			opl=$l2
			oth=2
		else
			wpl=$l2
			opl=$l1
			oth=1
		fi

		to=$(wan_timeout)
		success=0

		# Prefer the current WAN port (no role change) if it is linked.
		if [ "$wpl" = "1" ]; then
			if probe_wan_port "$wanp" "$to"; then
				success=1
			fi
		fi
		# Then try the other port if something is plugged into it.
		if [ "$success" = "0" ] && [ "$opl" = "1" ]; then
			if probe_wan_port "$oth" "$to"; then
				success=1
			fi
		fi

		if [ "$success" = "1" ]; then
			state=ON
			fail_count=0
			check_tick=0
			log "upstream found on WAN=port$(wan_port_current)"
		else
			fallback_no_upstream
			state=IDLE
		fi

		set -- $(links)
		prev_l1=$1
		prev_l2=$2
	fi
done
