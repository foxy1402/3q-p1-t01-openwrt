# Helpers for the scripts that talk to a cellular modem.

MODEM_LOCK=/var/run/wwan-modem.lock

# Run a command with a time limit in seconds, as the timeout program would
# (this BusyBox has none).  Output and exit status are the command's own,
# 124 when it had to be killed.  Needed because the modem built into the
# 3Q P1-T01 does not answer every request, and the tools' own timeouts do not
# cover all of their waits.  A command that ignores TERM is KILLed two
# seconds later, so a wedged tool cannot hold the modem lock forever.
limited() {
	local limit="$1" pid watchdog rc
	shift
	# a process group of its own, so that a killed command takes its children with it
	setsid "$@" &
	pid=$!
	( sleep "$limit"; kill -TERM -$pid 2>/dev/null
	  sleep 2; kill -KILL -$pid 2>/dev/null ) >/dev/null 2>&1 &
	watchdog=$!
	wait "$pid" 2>/dev/null; rc=$?
	kill "$watchdog" 2>/dev/null
	# the watchdog's sleep may outlive it; it only signals a dead group
	case "$rc" in 143|137) rc=124 ;; esac
	return "$rc"
}

# Take the turn on the modem, waiting up to the given number of seconds (none
# by default).  Returns 1 while another program has it: with two programs
# querying the modem at once, it stopped answering altogether once.
#
# The lock directory holds the owner's pid.  A lock is only taken over when
# its owner no longer runs, or when it is over two minutes old (every
# legitimate hold is bounded well below that: the longest single query is
# limited to 30 s).  Taking over renames the stale directory away first, so
# a successor's fresh lock can never be deleted by the previous owner, and
# modem_unlock only removes a lock this process still owns.
modem_lock() {
	local tries=0 max="${1:-0}" owner stale
	while ! mkdir "$MODEM_LOCK" 2>/dev/null; do
		owner=$(cat "$MODEM_LOCK/pid" 2>/dev/null)
		if { [ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null; } || \
		   [ -n "$(find "$MODEM_LOCK" -maxdepth 0 -mmin +2 2>/dev/null)" ]; then
			stale="$MODEM_LOCK.stale.$$.$tries"
			if mv "$MODEM_LOCK" "$stale" 2>/dev/null; then
				rm -rf "$stale"
			fi
			continue
		fi
		tries=$((tries + 1))
		[ "$tries" -gt "$max" ] && return 1
		sleep 1
	done
	echo "$$" > "$MODEM_LOCK/pid"
	WWAN_MODEM_LOCK_HELD=1
	export WWAN_MODEM_LOCK_HELD
}

modem_unlock() {
	# only the owner may release the turn; a lock taken over by a
	# successor (or never held by us) is left alone
	if [ "$(cat "$MODEM_LOCK/pid" 2>/dev/null)" = "$$" ]; then
		rm -f "$MODEM_LOCK/pid"
		rmdir "$MODEM_LOCK" 2>/dev/null
	fi
	WWAN_MODEM_LOCK_HELD=
	export WWAN_MODEM_LOCK_HELD
}
