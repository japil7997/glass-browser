(() => {
  const inv = (c, a) => window.__TAURI_INTERNALS__.invoke(c, a);
  addEventListener('DOMContentLoaded', async () => {
    if (top !== window) return;
    inv('visit', { title: document.title });
    const pw = document.querySelector('input[type=password]');
    if (!pw) return;
    const c = await inv('get_creds');
    if (!c.length) return;
    const u = [...document.querySelectorAll('input[type=text],input[type=email],input:not([type])')].find(i => i.offsetParent);
    const set = (el, v) => { el.value = v; el.dispatchEvent(new Event('input', { bubbles: true })); };
    if (u) set(u, c[0][0]);
    set(pw, c[0][1]);
  });
  document.addEventListener('submit', e => {
    const f = e.target, pw = f.querySelector('input[type=password]');
    if (!pw || !pw.value) return;
    const u = f.querySelector('input[type=text],input[type=email],input:not([type]):not([type=hidden])');
    if (confirm('이 계정 정보를 저장할까요?')) inv('save_cred', { user: u ? u.value : '', pw: pw.value });
  }, true);
  document.addEventListener('click', e => {
    const a = e.target.closest && e.target.closest('a[target=_blank]');
    if (a && a.href) { e.preventDefault(); inv('tab_new', { url: a.href }); }
  }, true);
})();
