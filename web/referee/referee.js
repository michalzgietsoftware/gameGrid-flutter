// VolleyRef referee fallback (S86, phase A3). Runs in the browser only; it sends nothing anywhere.
// Reads the match id from the path (/referee/<match uuid>) and the claim token from the fragment
// (#t=<token>&v=2), builds the volleyref:// link for the open button, then removes the fragment from the
// address bar so the token is not left in history. Unknown versions and malformed values show the
// "not valid" notice. No storage, no network calls, no logging.
(function () {
  'use strict';

  var PATH_RE = /^\/referee\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\/?$/i;
  var TOKEN_RE = /^[A-Za-z0-9_-]{1,128}$/;

  function show(id) {
    var el = document.getElementById(id);
    if (el) el.hidden = false;
  }

  function parseFragment(hash) {
    var out = {};
    try {
      hash.replace(/^#/, '').split('&').forEach(function (pair) {
        var i = pair.indexOf('=');
        if (i > 0) out[decodeURIComponent(pair.slice(0, i))] = decodeURIComponent(pair.slice(i + 1));
      });
    } catch (e) {
      return {}; // malformed percent-encoding: treated as an invalid code
    }
    return out;
  }

  var path = PATH_RE.exec(window.location.pathname);
  var params = parseFragment(window.location.hash || '');

  // strip the fragment from the address bar as early as possible (the values are already in memory)
  if (window.history && window.history.replaceState) {
    window.history.replaceState(null, '', window.location.pathname + window.location.search);
  }

  if (path && params.v === '2' && TOKEN_RE.test(params.t || '')) {
    var link = document.getElementById('open-app');
    if (link) {
      link.setAttribute('href', 'volleyref://referee/' + path[1] + '?t=' + params.t);
    }
    show('ready');
  } else {
    show('invalid');
  }
}());
