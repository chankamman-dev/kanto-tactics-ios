(() => {
  if (window.__duoResize) return;
  let vp = document.querySelector('meta[name="viewport"]');
  if (!vp) {
    vp = document.createElement("meta");
    vp.name = "viewport";
    document.head.appendChild(vp);
  }
  vp.content = "width=device-width,initial-scale=1,viewport-fit=cover";
  const s = document.createElement("style");
  s.textContent = `
    html, body { overscroll-behavior:none; -webkit-touch-callout:none; }
    .app, .hub { -webkit-user-select:none; user-select:none; }
    input, textarea, [contenteditable] { -webkit-user-select:text; user-select:text; font-size: max(16px, 1em); }
    .scene, .scene > div:first-child { width:100% !important; height:100% !important; }
    .scene canvas, .bench, .card, .it-slot { touch-action:none; }
    .hub-scroll, .hub-dock, .avt-strip { scrollbar-width:none; }
    .hub-herot, .hub-games { box-sizing:border-box; }
    @media (orientation:landscape) and (max-height:520px) {
      .hub-rail .hub-hero { min-height:280px!important; box-sizing:border-box; }
      .app .gear { min-height:36px; }
    }
    @media (max-height:760px) {
      html[data-layout="portrait"] { --card-h: clamp(68px,11.7vh,82px) !important; }
    }
    @media (min-height:761px) {
      html[data-layout="portrait"] .app .gear { min-width:48px; min-height:48px; }
      html[data-layout="portrait"] .app .btn-roll { min-width:48px; }
    }
    html[data-layout="portrait"]:not([data-pvp]) .app[data-duo-dock] .bottom > :is(.fight,.combatpanel) {
      margin-right:var(--duo-reserve)!important; width:auto!important;
    }
    .app[data-duo-dock] .itembar.bag:not(:has(.it-slot)) {
      position:fixed!important; top:var(--duo-y)!important; left:var(--duo-x)!important;
      margin:0!important; right:auto!important; bottom:auto!important; transform:none!important; z-index:15!important;
    }
  `;
  document.head.appendChild(s);
  let frame = 0, tail = 0;
  const box = el => el && el.getBoundingClientRect();
  let targets = [];
  const change = new ResizeObserver(() => queue());
  function dock(){
    frame = 0;
    const app = document.querySelector('.app');
    if (!app) return;
    const bag = app.querySelector('.itembar.bag');
    const fight = app.querySelector('.bottom > :is(.fight,.combatpanel)');
    const bench = app.querySelector('.bench'), shop = app.querySelector('.shop');
    const next = [bag,fight,bench,shop];
    if (next.some((e,i) => targets[i] !== e)) {
      change.disconnect();
      next.filter(Boolean).forEach(el => change.observe(el));
      targets = next;
    }
    const mode = document.documentElement.dataset.layout;
    const b = box(bag), f = box(fight), n = box(bench), t = box(shop);
    const reset = () => app.removeAttribute('data-duo-dock');
    if (!b?.width || !f?.width || !n?.width || !t?.width || bag.querySelector('.it-slot') ||
        document.documentElement.hasAttribute('data-pvp')) return reset();
    let x, y;
    if (mode === 'portrait') {
      x = n.right - b.width;
      y = f.top + (f.height - b.height) / 2;
      if (x - f.left < 134 || f.height < b.height-2 || y+b.height>n.top) return reset();
    } else if (mode === 'landscape') {
      x = n.left + Math.max(0, (n.width-b.width)/2);
      y = Math.max(n.bottom+2, Math.min(f.top + (f.height-b.height)/2, t.top-b.height-4));
      if (y+b.height > t.top-2 || x+b.width > f.left-6) return reset();
    } else if (mode === 'desktop') {
      // Keep the stats row clear of the active board and the right-hand battle key.
      x = Math.max(8, n.left-b.width-6);
      y = n.top-b.height-6;
      if (y < 80) return reset();
    } else return reset();
    if (x<0 || y<0 || x+b.width>innerWidth || y+b.height>innerHeight) return reset();
    const set = (key,num) => {
      const v = Math.round(num)+'px';
      if(app.style.getPropertyValue(key)!==v) app.style.setProperty(key,v);
    };
    set('--duo-reserve', mode==='portrait' ? b.width+8 : 0);
    set('--duo-x',x); set('--duo-y',y);
    if(app.dataset.duoDock!==mode) app.dataset.duoDock=mode;
  }
  function queue() {
    if (!frame) frame = requestAnimationFrame(dock);
  }
  const watch = new MutationObserver(list => {
    if (list.some(r => r.type === 'attributes' || [...r.addedNodes,...r.removedNodes].some(node=>node.nodeType===1))) queue();
  });
  watch.observe(document.body,{childList:true,subtree:true});
  watch.observe(document.documentElement,{attributes:true,attributeFilter:['data-layout','data-pvp','data-hud']});
  window.addEventListener('resize',queue);
  window.__duoResize = () => {
    clearTimeout(tail);
    queue();
    tail=setTimeout(()=>{
      window.dispatchEvent(new Event('resize'));
      window.visualViewport?.dispatchEvent(new Event('resize'));
      queue();
    },180);
  };
  window.__duoResize();
  try {
    Object.defineProperty(navigator,'vibrate',{configurable:true,value:pattern=>{
      window.webkit?.messageHandlers?.ktHaptics?.postMessage(Number(Array.isArray(pattern)?pattern[0]:pattern)||10);
      return true;
    }});
  } catch {}
})();
