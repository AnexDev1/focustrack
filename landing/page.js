{
  const about = {
    trends: 'Weeks side by side, your busiest hours, and what is creeping up.',
    apps: 'Every app over 7 or 28 days. Pick one for its own history, or block it on the spot.',
    health: 'Sleep, movement, breaks and heart rate for the day, and the week behind them.',
    breaks: 'When you were away from your phone, and for how long.',
  };
  const tabs = [...document.querySelectorAll('[role=tab]')];
  const mode = document.getElementById('mode');
  const img = document.getElementById('shot-img');
  let screen = 'trends';

  const show = () => {
    const theme = mode.getAttribute('aria-pressed') === 'true' ? 'dark' : 'light';
    img.src = `img/pc-${theme}-${screen}.webp`;
    img.alt = `The ${screen[0].toUpperCase() + screen.slice(1)} screen on a PC, ${theme} theme`;
    document.getElementById('shot-text').textContent = about[screen];
  };
  const pick = (tab) => {
    screen = tab.dataset.s;
    for (const t of tabs) {
      t.setAttribute('aria-selected', t === tab);
      t.tabIndex = t === tab ? 0 : -1;
    }
    document.getElementById('shot').setAttribute('aria-labelledby', tab.id);
    show();
  };
  tabs.forEach((tab, i) => {
    tab.addEventListener('click', () => pick(tab));
    tab.addEventListener('keydown', (e) => {
      const step = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
      if (!step) return;
      const next = tabs[(i + step + tabs.length) % tabs.length];
      pick(next);
      next.focus();
    });
  });
  mode.addEventListener('click', () => {
    mode.setAttribute('aria-pressed', mode.getAttribute('aria-pressed') !== 'true');
    show();
  });
  if (matchMedia('(prefers-color-scheme: dark)').matches) mode.click();

  // The two timers in the phone-to-PC picture.
  const clocks = [['t1', 252], ['t2', 1440]];
  const start = Date.now();
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
    setInterval(() => {
      for (const [id, from] of clocks) {
        const s = from + Math.floor((Date.now() - start) / 1000);
        document.getElementById(id).textContent =
          `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
      }
    }, 1000);
  }
}

// A smaller Android file, but only when the phone is clear about which one it
// needs: the wrong one won't install, and the usual link fits every phone.
if (/Android/.test(navigator.userAgent)) {
  const pick = (kind) => {
    for (const a of document.querySelectorAll('[data-apk]')) {
      a.href = a.href.replace('FocusTrack.apk', `FocusTrack-${kind}.apk`);
    }
  };
  if (/aarch64/.test(navigator.platform)) pick('arm64');
  else {
    navigator.userAgentData?.getHighEntropyValues?.(['architecture', 'bitness'])
      .then(({ architecture, bitness }) => {
        if (architecture !== 'arm') return;
        if (bitness === '64') pick('arm64');
        if (bitness === '32') pick('arm32');
      })
      .catch(() => {});
  }
}
