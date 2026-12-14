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
    /* Restrict insets to the affected row. The scene and its camera always see
       the entire WebView. All distances here are already in CSS pixels. */
    html[data-duo-edge] .hub-top {
      left:var(--kt-tl)!important; right:var(--kt-tr)!important;
      top:var(--kt-t)!important; width:auto!important; box-sizing:border-box;
    }
    html[data-duo-edge] .hub-games { padding-bottom:max(18px,var(--kt-home))!important; }
    html[data-duo-edge][data-layout="portrait"] .app .topbar.tb-main {
      left:calc(8px + var(--kt-tl))!important; right:calc(8px + var(--kt-tr))!important;
      width:auto!important; top:calc(8px + var(--kt-t))!important;
    }
    html[data-duo-edge][data-layout="portrait"] .app .topbar .pln-chip { translate:0 -10px; }
    html[data-duo-edge][data-layout="portrait"] .app .st-bar { translate:var(--kt-track-dx) 0!important; }
    html[data-duo-edge][data-layout="portrait"] .app .bottom {
      bottom:calc(8px + var(--kt-home))!important;
      width:calc(100vw - 36px)!important; max-width:calc(100vw - 36px)!important;
      --slot:clamp(30px,calc((100vw - 68px)/9),48px)!important;
      --bench-gap:4px!important;
    }
    html[data-duo-edge][data-layout="portrait"] .app .traits {
      padding-right:var(--kt-tr); box-sizing:border-box;
    }
    html[data-duo-edge][data-layout="portrait"] .app .dex-mini {
      top:max(calc(106px + var(--kt-t)),var(--kt-right-end))!important;
    }
    html[data-duo-edge][data-layout="landscape"] {
      --ins:12px!important; --strip-b:max(4px,calc(var(--kt-home) - 8px))!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .topbar.tb-main {
      left:max(20px,var(--kt-tl))!important; right:max(20px,var(--kt-tr))!important;
      width:auto!important; top:calc(3px + var(--kt-t))!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .bench {
      top:var(--kt-bench-top)!important;
      display:grid!important;
      grid-template-rows:repeat(5,var(--kt-unit))!important;
      grid-template-columns:repeat(2,var(--kt-unit))!important;
      gap:4px!important;
      width:calc(var(--kt-unit)*2 + 4px)!important;
      height:calc(var(--kt-unit)*5 + 16px)!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .bench > .slot {
      width:var(--kt-unit)!important; height:var(--kt-unit)!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .shop-landscape {
      width:auto!important; left:max(20px,var(--kt-bl))!important; right:max(20px,var(--kt-br))!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .bottom > :is(.fight,.combatpanel) {
      right:max(20px,var(--kt-fight-r))!important;
    }
    html[data-duo-edge][data-layout="landscape"] .app .traits {
      right:max(20px,var(--kt-tr))!important;
    }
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
  let geometry = window.__ktMetrics;
  const root = document.documentElement;
  function arrange(){
    if (!geometry?.edge) {
      root.removeAttribute('data-duo-edge');
      return;
    }
    const {top,bottom,cuts} = geometry;
    const w=innerWidth, h=innerHeight;
    const strip=h-Math.max(4,bottom-8)-72;
    let tl=0,tr=0,bl=0,br=0,leftEnd=0,rightEnd=0,fightR=0;
    for(const [x,y,r,b] of cuts){
      if(r<=0||b<=0||x>=w||y>=h) continue;
      const left=r<=w/2, right=x>=w/2;
      if(y<top+70 && b>top){
        if(left) { tl=Math.max(tl,r+4); leftEnd=Math.max(leftEnd,b+4); }
        if(right){ tr=Math.max(tr,w-x+4); rightEnd=Math.max(rightEnd,b+4); }
      }
      if(b>strip && y<h){
        if(left) bl=Math.max(bl,r+5);
        if(right) br=Math.max(br,w-x+5);
      }
      if(right && b>strip-54 && y<strip-4) fightR=Math.max(fightR,w-x+5);
    }
    const benchTop=Math.max(40+top,leftEnd);
    const unit=Math.max(29,Math.min(50,Math.floor((strip-benchTop-22)/5)));
    const trackShift=Math.min(20, Math.max(0, (tr-tl)*0.22));
    const values={'tl':tl,'tr':tr,'bl':bl,'br':br,'t':top,'home':bottom,'right-end':rightEnd,'track-dx':trackShift,
                  'bench-top':benchTop,'unit':unit,'fight-r':fightR};
    for(const [name,value] of Object.entries(values)){
      const k='--kt-'+name, v=Math.ceil(value)+'px';
      if(root.style.getPropertyValue(k)!==v) root.style.setProperty(k,v);
    }
    if (root.dataset.duoEdge!==geometry.pose) root.dataset.duoEdge=geometry.pose;
  }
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
      if (y+b.height > t.top-2 || x+b.width > f.left-6) {
        if(!geometry?.edge) return reset();
        x = n.right+8;
        y = 42+geometry.top;
        if (x+b.width>innerWidth/2 || geometry.cuts.some(([l,t,r,d])=>l<x+b.width&&r>x&&t<y+b.height&&d>y)) return reset();
      }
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
  window.addEventListener('resize',()=>{arrange();queue()});
  window.__duoResize = metrics => {
    if (metrics) geometry=metrics;
    arrange();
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
