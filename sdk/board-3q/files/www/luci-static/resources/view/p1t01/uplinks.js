'use strict';
'require form';
'require view';

return view.extend({
	render: function() {
		var m, m2, s, o;

		m = new form.Map('wanwatch', _('Internet failover'),
			_('When the wired internet stops working and the cellular connection works, traffic switches to cellular by itself and switches back when the cable recovers. This spends SIM data while it is active.'));

		s = m.section(form.TypedSection, 'main', _('Failover'));
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Watch the uplinks'),
			_('Drives the internet lights and the failover below.'));
		o.default = '1';

		o = s.option(form.Flag, 'failover', _('Switch to cellular automatically'),
			_('Turn this off if your SIM data is expensive and you would rather lose internet than spend it. The cellular connection itself is still used when there is no wired uplink at all.'));
		o.default = '1';

		o = s.option(form.Value, 'cell_interval', _('Cellular check interval (seconds)'),
			_('While the wired internet works, the cellular side is pinged this often to know it is ready. 30 seconds is about 0.3 MB of SIM data per day. 0 checks every few seconds and spends roughly 18 times as much — not recommended on metered data.'));
		o.datatype = 'uinteger';
		o.placeholder = '30';

		o = s.option(form.Flag, 'cell_check', _('Ping through cellular'),
			_('Off: never spend SIM data on checks; failover trusts the cellular interface being up.'));
		o.default = '1';

		m2 = new form.Map('autowan', _('Ethernet jacks'),
			_('Either jack can be the internet (WAN) jack; the router works out which by itself. Pin a jack here only if that ever guesses wrong, for example with a static-IP upstream.'));

		s = m2.section(form.TypedSection, 'main', _('AutoWAN'));
		s.anonymous = true;

		o = s.option(form.Flag, 'enabled', _('Automatic jack roles'));
		o.default = '1';

		o = s.option(form.ListValue, 'wan_port', _('Internet jack'));
		o.value('', _('Automatic'));
		o.value('1', _('Jack 1'));
		o.value('2', _('Jack 2'));
		o.rmempty = true;

		return Promise.all([ m.render(), m2.render() ]).then(function(nodes) {
			var div = E('div');
			nodes.forEach(function(n) { div.appendChild(n); });
			return div;
		});
	}
});
