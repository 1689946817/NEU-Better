(() => {
  if (location.origin !== 'https://pass.neu.edu.cn' || location.pathname !== '/tpass/login') return;
  const expected = __EXPECTED_ACCOUNT__;
  const nonce = __GUARD_NONCE__;
  if (window.__neuServiceAccountGuard) {
    window.__neuServiceAccountGuard.expected = expected;
    window.__neuServiceAccountGuard.nonce = nonce;
    return;
  }
  const state = {expected, nonce};
  window.__neuServiceAccountGuard = state;
  function send(status) {
    const payload = JSON.stringify({status, nonce:state.nonce});
    if (window.ServiceAccountGuard) window.ServiceAccountGuard.postMessage(payload);
    else if (window.chrome && window.chrome.webview) window.chrome.webview.postMessage({neuServiceAccountGuard:payload});
  }
  function guard(event) {
    const field = document.querySelector('#un, #username, input[name="username"]');
    if (!field || String(field.value || '').trim() !== state.expected) {
      event.preventDefault(); event.stopImmediatePropagation(); send('mismatch');
    } else send('matched');
  }
  document.addEventListener('submit', guard, true);
  document.addEventListener('click', event => {
    if (event.target.closest && event.target.closest('button[type="submit"], input[type="submit"], #login_submit, #login')) guard(event);
  }, true);
})();
