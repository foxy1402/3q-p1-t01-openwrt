#!/bin/sh

# OpenWrt's generic WWAN protocol with additions for this image:
#  - an APN of "auto" (or no APN) is looked up from the SIM's operator in
#    /usr/share/wwan/apn.list, see /usr/sbin/wwan-apn
#  - the options of the protocols it hands over to (QMI, MBIM, NCM, 3G) are
#    declared as well, so LuCI can offer them
#  - netifd waits a while between failed connection attempts instead of
#    starting the next one at once
#  - a modem that disappears and returns is connected again without anyone
#    having to reload the network configuration

. /lib/functions.sh
. ../netifd-proto.sh
. /usr/share/wwan/modem.sh
init_proto "$@"

INCLUDE_ONLY=1

ctl_device=""
dat_device=""
wwan_keep_profiles=0
# the program itself, found before the function of the same name below
UQMI=$(command -v uqmi)

# The APN is passed along with every connection request anyway, so the built-in
# modem is not asked to store it in one of its connection profiles.
# Every query takes the turn on the modem and gets an outer time limit as well
# (see modem.sh): five seconds more than uqmi's own timeout, which is 25
# seconds unless the call says otherwise.
uqmi() {
	local arg prev="" limit=30 rc
	case " $* " in
	*" --modify-profile "*) [ "$wwan_keep_profiles" = 1 ] && return 0 ;;
	esac
	for arg; do
		[ "$prev" = -t ] && limit=$((${arg%%[!0-9]*} / 1000 + 5))
		prev="$arg"
	done
	# without the turn on the modem the query is not made at all: two
	# programs asking at once can stop the modem answering
	modem_lock 10 || return 1
	limited "$limit" "${UQMI:-uqmi}" "$@"
	rc=$?
	modem_unlock
	return "$rc"
}

# When the modem vanishes in the middle of a connection attempt, the protocol
# scripts take the interface out of netifd's hands with this; netifd would then
# ignore every later start until its configuration was reloaded.  Leaving the
# interface to netifd lets the hotplug scripts start it again when the modem
# returns (see /usr/sbin/wwan-up).
proto_set_available() {
	[ "$2" = 0 ] && return 0
	json_init
	json_add_int action 5
	json_add_boolean available "$2"
	_proto_notify "$1"
}

# After a failed attempt netifd starts the next one at once.  Wait first: half
# a minute, then twice as long each time up to five minutes, so that a modem
# without coverage is not asked to register three times a minute and the log
# stays readable.  A pause of a quarter of an hour or more starts over.
wwan_retry_pause() {
	local file="/tmp/wwan-retry.$interface" now last=0 delay=15 i
	now=$(cut -d. -f1 /proc/uptime)
	[ -f "$file" ] && read last delay < "$file"
	[ $((now - last)) -lt 900 ] || delay=15
	delay=$((delay * 2))
	[ "$delay" -le 300 ] || delay=300
	echo "$now $delay" > "$file"

	echo "wwan[$$]" "Trying again in $delay seconds"
	i=0
	while [ "$i" -lt "$delay" ] && [ -e "$ctl_device" ]; do
		sleep 1
		i=$((i + 1))
	done
}

wwan_is_builtin() {
	local dev
	dev=$(readlink -f "/sys/class/usbmisc/$(basename "$ctl_device")/device" 2>/dev/null) || return 1
	[ "$(cat "${dev%/*}/idVendor" 2>/dev/null):$(cat "${dev%/*}/idProduct" 2>/dev/null)" = 1c9e:9b05 ]
}

proto_mbim_setup() { echo "wwan[$$] mbim proto is missing"; }
proto_qmi_setup() { echo "wwan[$$] qmi proto is missing"; }
proto_ncm_setup() { echo "wwan[$$] ncm proto is missing"; }
proto_3g_setup() { echo "wwan[$$] 3g proto is missing"; }
proto_directip_setup() { echo "wwan[$$] directip proto is missing"; }

[ -f ./mbim.sh ] && . ./mbim.sh
[ -f ./ncm.sh ] && . ./ncm.sh
[ -f ./qmi.sh ] && . ./qmi.sh
[ -f ./3g.sh ] && { . ./ppp.sh; . ./3g.sh; }
[ -f ./directip.sh ] && . ./directip.sh

proto_wwan_init_config() {
	available=1
	no_device=1

	proto_config_add_string apn
	proto_config_add_string auth
	proto_config_add_string username
	proto_config_add_string password
	proto_config_add_string pincode
	proto_config_add_string delay
	proto_config_add_string modes
	proto_config_add_string bus
	proto_config_add_string pdptype
	proto_config_add_boolean autoconnect
	proto_config_add_int timeout
	proto_config_add_int mtu
	proto_config_add_defaults
}

# Replace the APN option with the operator's APN unless the user set one.
wwan_auto_apn() {
	local apn
	json_get_var apn apn
	case "$apn" in
	auto|"")
		apn=$(/usr/sbin/wwan-apn "$ctl_device" "$driver")
		json_add_string apn "$apn"
		echo "wwan[$$]" "APN from the SIM's operator: ${apn:-none found, leaving it to the network}"
		;;
	esac
}

# A SIM is usable when it is ready or waiting for its PIN (the protocol scripts
# send the PIN).  A freshly powered SIM needs a few seconds, so give it time
# before reporting that there is none.
# Returns 0 = usable, 1 = none, 2 = locked, needs its PUK.
wwan_sim_usable() {
	local i state=""
	for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
		case "$driver" in
		qmi_wwan)
			state=$(uqmi -s -d "$ctl_device" -t 1000 --get-pin-status 2>/dev/null | jsonfilter -e '@.pin1_status' 2>/dev/null)
			# some modems do not know the first query, the SIM state has the same field
			[ -n "$state" ] || state=$(uqmi -s -d "$ctl_device" -t 1000 --uim-get-sim-state 2>/dev/null | jsonfilter -e '@.pin1_status' 2>/dev/null)
			case "$state" in
			verified|disabled|unblocked|enabled) return 0 ;;
			blocked|permanently_blocked) return 2 ;;
			esac
			;;
		cdc_mbim)
			state=$(modem_lock 10; limited 10 umbim -n -d "$ctl_device" pinstate 2>&1 | tr -d '\r'; modem_unlock)
			case "$state" in
			*Unlocked*) return 0 ;;
			*" - puk"*) return 2 ;;
			*" - "*pin*) return 0 ;;
			esac
			;;
		*) return 0 ;;
		esac
		# nothing known: a SIM that has an identity is there
		WWAN_IMSI=$(/usr/sbin/wwan-imsi "$ctl_device" "$driver")
		export WWAN_IMSI
		[ -n "$WWAN_IMSI" ] && return 0
		sleep 1
	done
	return 1
}

proto_wwan_setup() {
	local driver usb devicename desc bus

	json_get_vars bus

	if [ -L "/sys/bus/usb/devices/${bus}" ]; then
		if [ -f "/sys/bus/usb/devices/${bus}/idVendor" ] \
			&& [ -f "/sys/bus/usb/devices/${bus}/idProduct" ]; then
			local vendor product
			vendor=$(cat /sys/bus/usb/devices/${bus}/idVendor)
			product=$(cat /sys/bus/usb/devices/${bus}/idProduct)
			[ -f /lib/network/wwan/$vendor:$product ] && {
				usb=/lib/network/wwan/$vendor:$product
				devicename=$bus
			}
		else
			echo "wwan[$$]" "Specified usb bus ${bus} was not found"
			proto_notify_error "$interface" NO_USB
			proto_block_restart "$interface"
			return 1
		fi
	else
		echo "wwan[$$]" "Searching for a valid wwan usb device..."
		for a in $(ls /sys/bus/usb/devices); do
			local vendor product
			[ -z "$usb" -a -f /sys/bus/usb/devices/$a/idVendor -a  -f /sys/bus/usb/devices/$a/idProduct ] || continue
			vendor=$(cat /sys/bus/usb/devices/$a/idVendor)
			product=$(cat /sys/bus/usb/devices/$a/idProduct)
			[ -f /lib/network/wwan/$vendor:$product ] && {
				usb=/lib/network/wwan/$vendor:$product
				devicename=$a
			}
		done
	fi

	echo "wwan[$$]" "Using wwan usb device on bus $devicename"

	[ -n "$usb" ] && {
		local old_cb control data

		json_set_namespace wwan old_cb
		json_init
		json_load "$(cat "$usb")"
		json_select
		json_get_vars desc control data
		json_set_namespace "$old_cb"

		[ -n "$control" -a -n "$data" ] && {
			ttys=$(ls -d /sys/bus/usb/devices/$devicename/${devicename}*/tty?* /sys/bus/usb/devices/$devicename/${devicename}*/tty/tty?* | sed "s/.*\///g" | tr "\n" " ")
			ctl_device=/dev/$(echo $ttys | cut -d" " -f $((control + 1)))
			dat_device=/dev/$(echo $ttys | cut -d" " -f $((data + 1)))
			driver=comgt
		}
	}

	[ -z "$ctl_device" ] && for net in $(ls /sys/class/net/ | grep -e wwan -e usb); do
		[ -z "$ctl_device" ] || continue
		[ -n "$bus" ] && {
			[ $(readlink /sys/class/net/$net | grep $bus) ] || continue
		}
		driver=$(grep DRIVER /sys/class/net/$net/device/uevent | cut -d= -f2)
		case "$driver" in
		qmi_wwan|cdc_mbim)
			ctl_device=/dev/$(ls /sys/class/net/$net/device/usbmisc)
			;;
		sierra_net|cdc_ether|*cdc_ncm)
			ctl_device=/dev/$(cd /sys/class/net/$net/; find ../../../ -name ttyUSB* |xargs -n1 basename | head -n1)
			;;
		*) continue;;
		esac
		echo "wwan[$$]" "Using proto:$proto device:$ctl_device iface:$net desc:$desc"
	done

	[ -n "$ctl_device" ] || {
		echo "wwan[$$]" "No valid device was found"
		proto_notify_error "$interface" NO_DEVICE
		proto_block_restart "$interface"
		return 1
	}

	uci_set_state network "$interface" driver "$driver"
	uci_set_state network "$interface" ctl_device "$ctl_device"
	uci_set_state network "$interface" dat_device "$dat_device"

	# Without a usable SIM there is nothing to connect to: report it once
	# instead of retrying forever.
	wwan_sim_usable
	case $? in
	1)
		echo "wwan[$$]" "No usable SIM"
		proto_notify_error "$interface" NO_SIM
		proto_block_restart "$interface"
		return 1
		;;
	2)
		echo "wwan[$$]" "The SIM is locked and needs its PUK code"
		proto_notify_error "$interface" PUK_NEEDED
		proto_block_restart "$interface"
		return 1
		;;
	esac

	wwan_auto_apn

	[ "$driver" = qmi_wwan ] && wwan_is_builtin && wwan_keep_profiles=1

	case $driver in
	qmi_wwan)		proto_qmi_setup $@ ;;
	cdc_mbim)		proto_mbim_setup $@ ;;
	sierra_net)		proto_directip_setup $@ ;;
	comgt)			proto_3g_setup $@ ;;
	cdc_ether|*cdc_ncm)	proto_ncm_setup $@ ;;
	esac
	rc=$?
	[ "$rc" = 0 ] && { rm -f "/tmp/wwan-retry.$interface"; return 0; }

	# Some errors make the protocol scripts give up for good although they
	# clear by themselves, such as a modem that answers nothing for a while:
	# netifd may try again after the pause then.  A wrong PIN or a locked SIM
	# needs the user; those stay given up.
	errors=$(ubus call network.interface."$interface" status 2>/dev/null | jsonfilter -e "@['errors'][*].code" 2>/dev/null)
	case "$errors" in
	*SIM_ILLEGAL_STATE*|*SIM_NOT_INITIALIZED*|*PIN_STATUS_FAILED*|*NO_CID*)
		ubus call network.interface."$interface" up >/dev/null 2>&1 ;;
	esac
	[ "$(ubus call network.interface."$interface" status 2>/dev/null | jsonfilter -e '@.autostart' 2>/dev/null)" = true ] || return $rc

	[ -e "$ctl_device" ] || return $rc	# the modem is gone: started again when it returns
	wwan_retry_pause
	return $rc
}

proto_wwan_teardown() {
	local interface=$1
	local driver=$(uci_get_state network "$interface" driver)
	ctl_device=$(uci_get_state network "$interface" ctl_device)
	dat_device=$(uci_get_state network "$interface" dat_device)

	case $driver in
	qmi_wwan)		proto_qmi_teardown $@ ;;
	cdc_mbim)		proto_mbim_teardown $@ ;;
	sierra_net)		proto_directip_teardown $@ ;;
	comgt)			proto_3g_teardown $@ ;;
	cdc_ether|*cdc_ncm)	proto_ncm_teardown $@ ;;
	esac
}

add_protocol wwan
