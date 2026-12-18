(() => {
  if (window.__gb) return; window.__gb = 1;
  const inv = (c, a) => window.__TAURI_INTERNALS__.invoke(c, a);
  const L = {
    ko: { t: '이 사이트의 비밀번호를 저장할까요?', s: '저장', n: '나중에', f: '저장 실패' },
    en: { t: 'Save password for this site?', s: 'Save', n: 'Not Now', f: 'Could not save' },
    ja: { t: 'このサイトのパスワードを保存しますか？', s: '保存', n: '今はしない', f: '保存に失敗' },
    zh: { t: '要保存此网站的密码吗？', s: '保存', n: '暂不', f: '保存失败' },
    es: { t: '¿Guardar la contraseña de este sitio?', s: 'Guardar', n: 'Ahora no', f: 'Error al guardar' },
    de: { t: 'Passwort für diese Website speichern?', s: 'Sichern', n: 'Nicht jetzt', f: 'Speichern fehlgeschlagen' },
    fr: { t: 'Enregistrer le mot de passe de ce site ?', s: 'Enregistrer', n: 'Pas maintenant', f: 'Échec' }
  };
  const tx = L[(window.__GB_LANG || navigator.language || 'en').slice(0, 2)] || L.en;
  const textBefore = pw => {
    const all = [...document.querySelectorAll('input')];
    for (let k = all.indexOf(pw) - 1; k >= 0; k--) {
      const ty = (all[k].type || 'text').toLowerCase();
      if (['text', 'email', 'tel'].includes(ty) && (all[k].value || all[k].offsetParent)) return all[k];
    }
    return null;
  };
  const setv = (el, v) => {
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, v);
    el.dispatchEvent(new Event('input', { bubbles: true }));
    el.dispatchEvent(new Event('change', { bubbles: true }));
  };
  const banner = u => {
    if (document.getElementById('__gb')) return;
    const h = document.createElement('div'); h.id = '__gb';
    const s = h.attachShadow({ mode: 'closed' });
    s.innerHTML = '<style>.c{all:initial;display:block;position:fixed;top:16px;right:16px;z-index:2147483647;width:300px;box-sizing:border-box;padding:14px;border-radius:14px;font:13px -apple-system,"Segoe UI","Malgun Gothic",sans-serif;background:rgba(246,246,248,.94);color:#1d1d1f;box-shadow:0 8px 30px rgba(0,0,0,.3),0 0 0 .5px rgba(0,0,0,.15)}@media(prefers-color-scheme:dark){.c{background:rgba(50,50,54,.95);color:#f5f5f7}}b{display:block;margin-bottom:4px}span{display:block;opacity:.7;margin-bottom:12px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.r{display:flex;gap:8px;justify-content:flex-end}button{border:0;border-radius:8px;padding:6px 14px;font:inherit;cursor:pointer;background:rgba(128,128,128,.25);color:inherit}button.y{background:#0a84ff;color:#fff}</style><div class="c"><b></b><span></span><div class="r"><button class="n"></button><button class="y"></button></div></div>';
    const q = x => s.querySelector(x);
    q('b').textContent = tx.t; q('span').textContent = (u ? u + ' · ' : '') + location.hostname;
    q('.n').textContent = tx.n; q('.y').textContent = tx.s;
    q('.n').onclick = () => { inv('drop_pending'); h.remove(); };
    q('.y').onclick = async () => { if (await inv('commit_pending')) h.remove(); else q('b').textContent = tx.f; };
    document.documentElement.appendChild(h);
  };
  let busy = false;
  const grab = () => {
    const pw = [...document.querySelectorAll('input[type=password]')].find(p => p.value);
    if (!pw || busy) return;
    busy = true;
    const u = textBefore(pw);
    inv('pend_cred', { user: u ? u.value : '', pw: pw.value });
    let n = 0;
    const iv = setInterval(async () => {
      if (!document.querySelector('input[type=password]')) {
        clearInterval(iv); busy = false;
        const x = await inv('pending_user'); if (x !== null) banner(x);
      } else if (++n > 10) { clearInterval(iv); busy = false; }
    }, 700);
  };
  document.addEventListener('submit', grab, true);
  document.addEventListener('keydown', e => { if (e.key === 'Enter') grab(); }, true);
  document.addEventListener('click', e => {
    const a = e.target.closest && e.target.closest('a[target=_blank]');
    if (a && a.href) { e.preventDefault(); inv('tab_new', { url: a.href }); return; }
    if (e.target.closest && e.target.closest('button,input[type=submit],input[type=button],[role=button],a')) grab();
  }, true);
  addEventListener('DOMContentLoaded', async () => {
    if (top !== window) return;
    inv('visit', { title: document.title });
    const pw = document.querySelector('input[type=password]');
    if (!pw) { const x = await inv('pending_user'); if (x !== null) banner(x); return; }
    inv('drop_pending');
    const c = await inv('get_creds');
    if (!c.length) return;
    const u = textBefore(pw);
    if (u) setv(u, c[0][0]);
    setv(pw, c[0][1]);
  });
})();
