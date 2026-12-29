// Public site code only. The dashboard and its credentials stay private.
(() => {
  const site = 'maclaunchpad';
  const root = 'https://jonsonyuyi.github.io/MacLaunchpad/';
  if (!site || !location.href.startsWith(root) || window.top !== window ||
      navigator.globalPrivacyControl || navigator.doNotTrack === '1' || navigator.webdriver) return;

  // Canonical paths merge / and /index.html and exclude user-supplied URLs.
  const canonical = document.querySelector('link[rel="canonical"]')?.href;
  if (!canonical?.startsWith(root)) return;
  const home = canonical === root || canonical === root + 'index.en.html';
  const lang = document.documentElement.lang === 'en' ? 'en' : 'zh';
  // Keep the shared URL identifiable without a query string or a referrer.
  const xhsPath = new URL('xhs/', root).pathname;
  const xhs = home && (location.pathname === xhsPath || location.pathname === xhsPath + 'index.html');

  function source() {
    if (xhs) return 'Xiaohongshu';
    if (home && new URLSearchParams(location.search).get('utm_source') === 'zhihu') {
      return 'Zhihu article';
    }
    if (!/^https?:\/\//i.test(document.referrer)) return '';
    const from = new URL(document.referrer);
    return from.origin === location.origin ? '' : from.origin;
  }

  // GoatCounter /count accepts GET. No external script, cookies or full referrer.
  function count(params) {
    const url = 'https://' + site + '.goatcounter.com/count?' + new URLSearchParams(params);
    fetch(url, {
      mode: 'cors', credentials: 'omit', referrerPolicy: 'no-referrer',
      keepalive: true, cache: 'no-store', redirect: 'error'
    }).catch(() => {}); // A blocked counter must never interrupt navigation.
  }

  function start() {
    count({p: xhs ? xhsPath : new URL(canonical).pathname, t: document.title, r: source()});
    // Normal visits are session-based. Count each home load and DMG click separately.
    if (home) count({p: 'home-view-' + lang, t: 'Home views (' + lang + ')', e: 1, ns: 1});
    const installer = document.querySelector('.downloads a.installer[download][href$=".dmg"]');
    installer?.addEventListener('click', () => {
      count({p: 'download-dmg-' + lang, t: 'DMG clicks (' + lang + ')', e: 1, ns: 1});
    });
  }

  if (document.prerendering) document.addEventListener('prerenderingchange', start, {once: true});
  else start();
})();
