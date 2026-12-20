'use strict';
'require form';
'require network';

network.registerErrorCode('NO_DEVICE', _('Modem not found'));
network.registerErrorCode('NO_SIM', _('No usable SIM card'));
network.registerErrorCode('PINCODE_REQUIRED', _('PIN required'));
network.registerErrorCode('PIN_NOT_SPECIFIED', _('PIN required'));
network.registerErrorCode('PIN_FAILED', _('PIN verification failed'));
network.registerErrorCode('PUK_NEEDED', _('SIM locked, PUK required'));
network.registerErrorCode('NETWORK_REGISTRATION_FAILED', _('Network registration failed'));
network.registerErrorCode('NO_APN', _('No APN specified'));
network.registerErrorCode('CALL_FAILED', _('Call failed'));

return network.registerProtocol('wwan', {
	getI18n: function() {
		return _('Cellular modem');
	},

	getIfname: function() {
		return this._ubus('l3_device') || 'wwan-%s'.format(this.sid);
	},

	getPackageName: function() {
		return 'wwan';
	},

	isFloating: function() {
		return true;
	},

	isVirtual: function() {
		return true;
	},

	getDevices: function() {
		return null;
	},

	containsDevice: function(ifname) {
		return (network.getIfnameOf(ifname) == this.getIfname());
	},

	renderFormOptions: function(s) {
		var o;

		o = s.taboption('general', form.Value, 'apn', _('APN'),
			_('Leave empty (or "auto") to use the internet APN of the SIM\'s operator.'));
		o.value('auto', _('Automatic, from the SIM'));
		o.rmempty = true;

		o = s.taboption('general', form.Value, 'pincode', _('PIN'));
		o.datatype = 'and(uinteger,minlength(4),maxlength(8))';
		o.password = true;

		o = s.taboption('general', form.ListValue, 'auth', _('Authentication Type'));
		o.value('both', 'PAP/CHAP');
		o.value('pap', 'PAP');
		o.value('chap', 'CHAP');
		o.value('none', 'NONE');
		o.default = 'none';

		o = s.taboption('general', form.Value, 'username', _('PAP/CHAP username'));
		o.depends('auth', 'pap');
		o.depends('auth', 'chap');
		o.depends('auth', 'both');

		o = s.taboption('general', form.Value, 'password', _('PAP/CHAP password'));
		o.depends('auth', 'pap');
		o.depends('auth', 'chap');
		o.depends('auth', 'both');
		o.password = true;

		o = s.taboption('general', form.ListValue, 'pdptype', _('PDP Type'));
		o.value('ip', 'IPv4');
		o.value('ipv4v6', 'IPv4/IPv6');
		o.value('ipv6', 'IPv6');
		o.default = 'ip';

		o = s.taboption('advanced', form.Value, 'timeout',
			_('Wait time for SIM and network'),
			_('Seconds to wait for the SIM and for network registration before giving up.'));
		o.placeholder = '10';
		o.datatype = 'min(1)';

		o = s.taboption('advanced', form.Value, 'mtu', _('Override MTU'));
		o.placeholder = '1500';
		o.datatype = 'range(576,9200)';

		o = s.taboption('advanced', form.Flag, 'defaultroute',
			_('Use default gateway'),
			_('If unchecked, no default route is configured'));
		o.default = o.enabled;

		o = s.taboption('advanced', form.Value, 'metric',
			_('Use gateway metric'),
			_('Connections with a lower metric are preferred. The wired uplink uses 10 and this interface defaults to 50, so the modem is the fallback; failover temporarily uses 5.'));
		o.placeholder = '50';
		o.datatype = 'uinteger';
		o.depends('defaultroute', '1');

		o = s.taboption('advanced', form.Flag, 'peerdns',
			_('Use DNS servers advertised by the network'),
			_('If unchecked, the advertised DNS server addresses are ignored'));
		o.default = o.enabled;
	}
});
