(() => {
  const dialog = document.querySelector('#entry');
  const svg = dialog.querySelector('svg');
  const button = dialog.querySelector('button');
  const thumb = button.querySelector('span');
  const time = dialog.querySelector('time');
  const reduce = matchMedia('(prefers-reduced-motion: reduce)');
  const strokes = [
    '0,90 0,0 36,48 72,0 72,90',
    '12,0 60,0|36,0 36,90|12,90 60,90',
    '0,90 0,0 54,0 72,14 72,32 54,46 0,46|32,46 72,90',
    '0,90 36,0 72,90|14,56 58,56',
    '72,14 56,0 16,0 0,16 0,74 16,90 56,90 72,76',
    '0,0 0,90 72,90',
    '72,0 0,0 0,90 72,90|0,45 58,45'
  ];
  const dots = [];
  let delay = 0;
  strokes.forEach((letter, index) => {
    for (const points of letter.split('|')) {
      const line = document.createElementNS(svg.namespaceURI, 'path');
      line.setAttribute('d', 'M' + points);
      const length = line.getTotalLength();
      const count = Math.round(length / 12);
      for (let i = 0; i <= count; i++) {
        const {x,y} = line.getPointAtLength(length * i / count);
        const cx = 12 + index * 104 + x;
        if (dots.some(d => Math.hypot(d.cx - cx, d.y - y) < 7)) continue;
        const dot = document.createElementNS(svg.namespaceURI, 'circle');
        dot.setAttribute('cx', cx);
        dot.setAttribute('cy', y + 10);
        dot.setAttribute('r', 3.4);
        svg.append(dot);
        dots.push({cx,y,dot,delay});
        delay += 26;
      }
    }
    delay += 80;
  });
  let timer;
  function clock() {
    const now = new Date();
    const date = document.createElement('small');
    date.textContent = now.toLocaleDateString('en-US',{weekday:'long', month:'long',day:'numeric'});
    time.replaceChildren(date,now.toLocaleTimeString('en-US',{hour:'numeric',minute:'2-digit'}));
  }
  function open() {
    clock();
    dialog.showModal();
    timer = setInterval(clock, 1000);
    if (reduce.matches || document.body.classList.contains('motion-paused')) return;
    const duration = delay * 1.45 + 1000;
    for (const d of dots) {
      const out = delay + 700 + d.delay * .45;
      d.dot.animate([0,d.delay,d.delay+240,out,out+240,duration].map((ms,i) =>
        ({offset:ms/duration, opacity:i===2 || i===3 ? 1 : 0, easing:'ease-in-out'})),
        {duration,iterations:Infinity});
    }
  }
  dialog.onclose = () => {
    clearInterval(timer);
    svg.getAnimations({subtree:true}).forEach(a => a.cancel());
    try { sessionStorage.setItem('miracle-entered','1'); } catch {}
  };
  let dragged = false;
  button.onclick = e => {
    if (!dragged || e.detail === 0) dialog.close();
  };
  button.onpointerdown = e => {
    if (!e.isPrimary || e.button !== 0) return;
    dragged = false;
    const start = e.clientX;
    const travel = button.clientWidth - thumb.offsetWidth - 8;
    thumb.style.transition = 'none';
    button.setPointerCapture(e.pointerId);
    button.onpointermove = event => {
      dragged ||= Math.abs(event.clientX - start) > 6;
      const distance = Math.min(travel, Math.max(0,event.clientX-start));
      thumb.style.transform = 'translateX('+distance+'px)';
    };
    button.onpointerup = event => {
      if (event.clientX - start >= travel * .88) dialog.close();
    };
    button.onlostpointercapture = () => {
      button.onpointerup = null;
      thumb.style.transition = reduce.matches ? 'none' : 'transform .22s ease-out';
      button.onpointermove = null;
      thumb.style.transform = '';
    };
  };
  document.querySelector('#replay').onclick = open;
  let seen = false;
  try { seen = sessionStorage.getItem('miracle-entered'); } catch {}
  if (!seen && !location.hash && !reduce.matches) open();
})();
