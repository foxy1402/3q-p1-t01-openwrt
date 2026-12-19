'use strict';
'require baseclass';
'require rpc';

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
		E('td', { 'class': 'td left' }, [ value || '' ])
	]);
}

function text(map, key) {
	return map[key] || key || '';
}

return baseclass.extend({
	title: _('Cellular modem'),

	load: function() {
		return L.resolveDefault(callStatus(), {});
	},

	render: function(data) {
		var s = data || {},
		    table = E('table', { 'class': 'table' });

		if (!s.found) {
			table.appendChild(row(_('Modem'), _('not detected')));
			return table;
		}

		table.appendChild(row(_('Modem'), s.model || _('Unknown model')));
		table.appendChild(row(_('SIM'), text(simText, s.sim) + (s.operator ? ' (' + s.operator + ')' : '')));
		table.appendChild(row(_('Network'), text(registrationText, s.registration) + (s.technology ? ', ' + s.technology : '')));
		table.appendChild(row(_('Signal'), signalText[Math.min(4, Math.max(0, +(s.bars || 0)))] + (s.signal ? ' (' + s.signal + ')' : '')));
		table.appendChild(row(_('Connection'), (s.interface ? s.interface + ': ' : '') + (s.up ? _('connected') : _('not connected')) + (s.address ? ', ' + s.address : '') + (s.apn ? ', APN ' + s.apn : '')));
		if (s.hint && s.hint.length)
			table.appendChild(row(_('Status'), s.hint));

		return table;
	}
});
