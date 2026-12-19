# Helpers for the scripts that talk to a cellular modem.

MODEM_LOCK=/var/run/wwan-modem.lock

# Run a command with a time limit in seconds, as the timeout program would
# (this BusyBox has none).  Output and exit status are the command's own,
# 124 when it had to be killed.  Needed because the modem built into the
# 3Q P1-T01 does not answer every request, and the tools' own timeouts do not
# cover all of their waits.
limited() {
	local limit="$1" pid watchdog rc
	shift
	# a process group of its own, so that a killed command takes its children with it
	setsid "$@" &
	pid=$!
	( sleep "$limit"; kill -TERM -- "-$pid" 2>/dev/null ) >/dev/null 2>&1 &
	watchdog=$!
	wait "$pid" 2>/dev/null; rc=$?
	kill "$watchdog" 2>/dev/null
	[ "$rc" = 143 ] && rc=124
	return "$rc"
}

# Take the turn on the modem, waiting up to the given number of seconds (none
# by default).  Returns 1 while another program has it: with two programs
# querying the modem at once, it stopped answering altogether once.
modem_lock() {
	local tries=0 max="${1:-0}" owner
	until mkdir "$MODEM_LOCK" 2>/dev/null; do
		# the turn of a program that no longer runs, or that it has held for a minute, is free
		owner=$(cat "$MODEM_LOCK/pid" 2>/dev/null)
		if { [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; } || [ -n "$(find "$MODEM_LOCK" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
			modem_unlock
			continue
		fi
		tries=$((tries + 1))
		[ "$tries" -gt "$max" ] && return 1
		sleep 1
	done
	echo "$$" > "$MODEM_LOCK/pid"
}

modem_unlock() {
	rm -f "$MODEM_LOCK/pid"
	rmdir "$MODEM_LOCK" 2>/dev/null
}
