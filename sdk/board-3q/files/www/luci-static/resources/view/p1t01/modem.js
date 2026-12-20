'use strict';
'require poll';
'require rpc';
'require view';

var callStatus = rpc.declare({
	object: 'wwan',
	method: 'status',
	expect: {}
});

var simText = {
	ready: _('Ready'),
	absent: _('Not inserted'),
	pin: _('PIN required'),
	puk: _('PUK required'),
	unknown: _('Unknown')
};

var registrationText = {
	registered: _('Registered'),
	roaming: _('Registered, roaming'),
	searching: _('Searching'),
	denied: _('Refused by the network'),
	none: _('Not registered'),
	unknown: _('Unknown')
};

var signalText = [ _('No signal'), _('Weak'), _('Fair'), _('Good'), _('Excellent') ];

function row(label, value) {
	return E('tr', { 'class': 'tr' }, [
		E('td', { 'class': 'td left', 'width': '33%' }, [ label ]),
		E('td', { 'class': 'td left' }, Array.isArray(value) ? value : [ value || '' ])
	]);
}

function text(map, key) {
	return map[key] || key || '';
}

return view.extend({
	load: function() {
		return callStatus();
	},

	render: function(data) {
		var container = E('div');

		this.showState(container, data);

		poll.add(L.bind(function() {
			return callStatus().then(L.bind(function(state) {
				this.showState(container, state);
			}, this)).catch(function() {
				/* keep last state; next poll retries */
			});
		}, this), 10);

		return container;
	},

	showState: function(container, state) {
		var s = state || {},
		    bars = Math.min(4, Math.max(0, +(s.bars || 0))),
		    content = [],
		    link;

		while (container.firstChild)
			container.removeChild(container.firstChild);

		if (!s.found) {
			content.push(E('p', { 'class': 'label warning' }, _('No cellular modem was detected.')));
			content.push(E('p', {}, _('The built-in modem and most mini-PCIe LTE cards are recognised by themselves. A card that was just fitted needs a restart of the router.')));
		}
		else {
			content.push(E('table', { 'class': 'table' }, [
				row(_('Modem'), [ s.model || _('Unknown model') ].concat(s.netdev ? [ ' (', s.netdev, ', ', s.driver, ')' ] : [])),
				row(_('SIM'), [ text(simText, s.sim) ].concat(s.operator ? [ ' (', s.operator, ')' ] : [])),
				row(_('Network'), [ text(registrationText, s.registration) ].concat(s.technology ? [ ', ', s.technology ] : [])),
				row(_('Signal'), signalText[bars] + (s.signal ? ' (' + s.signal + ')' : '')),
				row(_('APN'), [ s.apn || _('none') ].concat(s.apn_auto ? [ ' (', _('automatic'), ')' ] : [])),
				row(_('Connection'), [
					s.interface || _('no interface configured'),
					s.up ? _('connected') : _('not connected'),
					s.address || ''
				].filter(function(v) { return v.length > 0; }).join(', '))
			]));

			if (s.hint && s.hint.length)
				content.push(E('p', {}, [ s.hint ]));

			if (s.interface) {
				link = L.url('admin', 'network', 'network', s.interface);
				content.push(E('p', {}, E('a', { 'href': link }, _('Settings of the %s interface').format(s.interface))));
			}
		}

		while (content.length)
			container.appendChild(content.shift());
	}
});
