(() => {
  const header = document.querySelector('.nav');
  const nav = header.querySelector('nav');
  const menu = document.createElement('button');
  menu.className = 'menu-toggle';
  menu.textContent = 'Menu';
  nav.id = 'site-links';
  menu.setAttribute('aria-controls',nav.id);
  nav.before(menu);
  function expand(open){
    menu.setAttribute('aria-expanded',String(open));
    header.classList.toggle('expanded',open);
  }
  expand(false);
  menu.onclick = () => expand(!header.classList.contains('expanded'));
  document.addEventListener('click',e => { if(e.target !== menu) expand(false); });
  document.addEventListener('keydown',e => {
    if(e.key === 'Escape' && header.classList.contains('expanded')){
      expand(false);
      menu.focus();
    }
  });
  header.addEventListener('focusout',e => { if(!header.contains(e.relatedTarget)) expand(false); });

  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const paused = () => reduced.matches || document.body.classList.contains('motion-paused');
  // Ease discrete wheel steps. Leave trackpads, zoom, touch and nested scrollers native.
  let destination, wheelFrame, previousTime;
  function stopWheel(){
    cancelAnimationFrame(wheelFrame);
    wheelFrame = undefined;
  }
  function glide(time){
    if(paused()) return stopWheel();
    destination = Math.min(destination,Math.max(0,document.documentElement.scrollHeight-innerHeight));
    const remaining = destination-scrollY;
    const ease = 1-Math.exp(-Math.max(8,time-previousTime)/82);
    previousTime = time;
    const done = Math.abs(remaining)<6;
    window.scrollTo({top:done ? destination : scrollY+remaining*ease,behavior:'instant'});
    if(done) stopWheel();
    else wheelFrame = requestAnimationFrame(glide);
  }
  window.addEventListener('wheel',event => {
    const {deltaMode,deltaY,deltaX,target} = event;
    const discrete = deltaMode===1 || (deltaMode===0 && Math.abs(deltaY)>=100 && deltaY%100===0);
    if(!discrete || paused() || !event.cancelable || event.defaultPrevented ||
       deltaX || event.ctrlKey || event.metaKey || event.shiftKey || !deltaY ||
       document.querySelector('dialog[open]') || target.closest?.('textarea,select,[contenteditable],.guide-table-wrap,.format-tabs')){
      stopWheel();
      return;
    }
    const delta = deltaMode===1 ? deltaY*32 : deltaY;
    const origin = wheelFrame && (destination-scrollY)*delta>0 ? destination : scrollY;
    destination = Math.max(0,Math.min(document.documentElement.scrollHeight-innerHeight,origin+delta));
    event.preventDefault();
    if(!wheelFrame){
      previousTime = performance.now();
      wheelFrame = requestAnimationFrame(glide);
    }
  },{passive:false});
  for(const type of ['pointerdown','keydown','touchstart','hashchange','resize','blur']){
    window.addEventListener(type,stopWheel,{passive:true});
  }

  const sections = [...document.querySelectorAll('.guide-toc a[href^="#"]')]
    .map(link => ({link,section:document.getElementById(link.hash.slice(1))})).filter(item => item.section);
  const theater = document.querySelector('.tour-theater');
  const footer = document.querySelector('footer');
  let frame;
  function paint(){
    frame = null;
    header.classList.toggle('scrolled',scrollY > 65);
    const progress = scrollY / Math.max(1,document.documentElement.scrollHeight-innerHeight);
    if(sections.length){
      header.style.setProperty('--progress',Math.min(progress,1));
      const active = sections.filter(item => item.section.getBoundingClientRect().top < innerHeight*.35).pop();
      for(const item of sections){
        if(item === (progress >= .998 ? sections.at(-1) : active)) item.link.setAttribute('aria-current','location');
        else item.link.removeAttribute('aria-current');
      }
    }
    const entrance = el => paused() ? 1 : Math.min(1,Math.max(0,(innerHeight-el.getBoundingClientRect().top)/(innerHeight*.65)));
    if(theater) theater.style.setProperty('--scale',.92+.08*entrance(theater));
    footer.style.setProperty('--rise',(1-entrance(footer))*60+'px');
  }
  function schedule(){ if(!frame) frame = requestAnimationFrame(paint); }
  window.addEventListener('scroll',schedule,{passive:true});
  window.addEventListener('resize',schedule);
  window.addEventListener('load',schedule);
  reduced.addEventListener('change',schedule);
  document.addEventListener('miracle-motion-change',schedule);
  paint();

  // Keep content visible without JS and when navigating by keyboard or fragment.
  const observer = new IntersectionObserver(entries => {
    for(const {target,isIntersecting} of entries){
      if(!isIntersecting) continue;
      observer.unobserve(target);
      if(paused() || target.matches(':target, :focus-within')) continue;
      const row = target.parentElement;
      const siblings = target.matches('.shots article,.platform-card') ? [...row.children] : [];
      const delay = siblings.filter(el => el.offsetTop === target.offsetTop && el.offsetLeft < target.offsetLeft).length * 75;
      target.animate([{opacity:0,transform:'translateY(26px)'},{opacity:1,transform:'translateY(0)'}],
        {duration:680,delay,easing:'cubic-bezier(.2,.75,.2,1)',fill:'backwards'});
    }
  },{rootMargin:'0px 0px -3% 0px'});
  document.querySelectorAll('.shots article,.tour-heading,.tour-platforms,.formats-heading,.format-tabs,.format-panel,.download-content>h2,.platform-card,.guide-content section>h2,.guide-platforms article').forEach(el=>observer.observe(el));
})();
