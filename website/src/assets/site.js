{
  const root = document.documentElement;
  const en = root.lang === 'en';
  const btn = document.getElementById('theme');
  const order = ['auto', 'light', 'dark'];
  const names = en ? ['Theme: auto', 'Theme: light', 'Theme: dark'] : ['Tema: otomatis', 'Tema: terang', 'Tema: gelap'];
  const paint = () => { btn.title = names[order.indexOf(root.dataset.theme || 'auto')]; btn.setAttribute('aria-label', btn.title); };
  btn.addEventListener('click', () => {
    const next = order[(order.indexOf(root.dataset.theme || 'auto') + 1) % 3];
    if (next === 'auto') delete root.dataset.theme; else root.dataset.theme = next;
    try { next === 'auto' ? localStorage.removeItem('dn-theme') : localStorage.setItem('dn-theme', next); } catch (e) { /* storage unavailable */ }
    paint();
  });
  paint();

  const menu = document.querySelector('.menu-btn'), nav = document.getElementById('nav');
  const setMenu = (open) => { nav.classList.toggle('open', open); menu.setAttribute('aria-expanded', String(open)); };
  menu.addEventListener('click', () => setMenu(!nav.classList.contains('open')));
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && nav.classList.contains('open')) { setMenu(false); menu.focus(); }
  });

  // Same lines and order as WatermarkContent in the app. Nothing typed here is sent or stored.
  const demo = document.getElementById('demo');
  if (demo) {
    demo.classList.remove('no-js');
    const $ = (id) => document.getElementById(id);
    const months = ['JANUARI', 'FEBRUARI', 'MARET', 'APRIL', 'MEI', 'JUNI', 'JULI', 'AGUSTUS', 'SEPTEMBER', 'OKTOBER', 'NOVEMBER', 'DESEMBER'];
    const date = (d) => `${d.getDate()} ${months[d.getMonth()]} ${d.getFullYear()}`;
    const iso = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
    const today = new Date(), week = new Date(today);
    week.setDate(week.getDate() + 7);
    $('d-until').value = iso(week);
    $('d-until').min = iso(today);
    const NS = 'http://www.w3.org/2000/svg';
    const draw = () => {
      const [y, m, d] = $('d-until').value.split('-').map(Number);
      const lines = [
        `KHUSUS UNTUK ${$('d-purpose').value}`,
        $('d-to').value.trim().replace(/\s+/g, ' ').toUpperCase(),
        `DIBUAT: ${date(today)}`,
        y ? `BERLAKU HINGGA: ${date(new Date(y, m - 1, d))}` : '',
        'DILARANG DIGUNAKAN UNTUK TUJUAN LAIN',
      ].filter(Boolean);
      const layer = $('d-mark');
      layer.replaceChildren();
      layer.setAttribute('fill-opacity', $('d-ink').value / 100);
      const longest = Math.max(...lines.map((l) => l.length));
      const size = Math.min(12.5, 270 / (longest * 0.62)), step = size * 1.3;
      const w = 330, h = lines.length * step * 1.55;
      for (let r = -4; r <= 4; r++) for (let c = -2; c <= 2; c++) {
        const t = document.createElementNS(NS, 'text');
        t.setAttribute('font-size', size);
        lines.forEach((l, i) => {
          const s = document.createElementNS(NS, 'tspan');
          s.setAttribute('x', c * w + (r % 2 ? w / 2 : 0));
          s.setAttribute('y', r * h + i * step);
          s.textContent = l;
          t.append(s);
        });
        layer.append(t);
      }
      $('d-hide').toggleAttribute('hidden', !$('d-redact').checked);
      $('d-hide').style.display = $('d-redact').checked ? '' : 'none';
    };
    demo.addEventListener('input', draw);
    draw();
  }
}
