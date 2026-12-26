// One preference for the whole site. Set it in the head, before the first paint.
(() => {
  const key = 'maclaunchpad.theme';
  const root = document.documentElement;
  const normalize = value => value === 'dark' ? 'dark' : 'light';
  const read = () => {
    try { return normalize(localStorage.getItem(key)); }
    catch { return null; }
  };

  const stored = read();
  let useLink = stored === null;
  root.dataset.theme = stored ?? normalize(new URL(location.href).searchParams.get('theme'));

  function apply(mode) {
    root.dataset.theme = mode;
    for (const button of document.querySelectorAll('.appearance button')) {
      button.setAttribute('aria-pressed', String(button.dataset.mode === mode));
    }
  }

  function select(mode) {
    apply(mode);
    try {
      localStorage.setItem(key, mode);
      useLink = false;
    } catch {
      useLink = true;
      const url = new URL(location.href);
      url.searchParams.set('theme', mode);
      try { history.replaceState(history.state, '', url.href); } catch {}
    }
  }

  function sync() {
    apply((!useLink && read()) || root.dataset.theme);
  }

  document.addEventListener('DOMContentLoaded', () => {
    sync();
    for (const button of document.querySelectorAll('.appearance button')) {
      button.addEventListener('click', () => select(button.dataset.mode));
    }
  });
  window.addEventListener('storage', event => {
    if (event.key === key || event.key === null) sync();
  });
  window.addEventListener('pageshow', sync);
  window.addEventListener('focus', sync);
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden) sync();
  });

  // When storage is blocked, pass the choice on local page navigation only.
  document.addEventListener('click', event => {
    if (!useLink) return;
    const a = event.target.closest('a[href]:not([download])');
    if (!a || !/^(?:\.\.\/|\.\/)?(?:read\/)?[\w.-]+\.html(?:[?#]|$)/.test(a.getAttribute('href'))) return;
    const url = new URL(a.href);
    url.searchParams.set('theme', root.dataset.theme);
    a.href = url.href;
  });
})();
