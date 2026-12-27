(() => {
  const screens = [
    ['Home','Home','Drop files on the home screen to find compatible tools.'],
    ['AllTools','All Tools','Search 608 tools by name or browse by file type. Star the ones you use most.'],
    ['QuickActions','Quick Actions','Switch between converting, editing and organizing a selection of files.'],
    ['Presets','Presets','Choose a wheel, a compact grid or a keyboard launcher for Finder.'],
    ['Studios','Studios','Compare two images, remove a background or create an app icon.'],
    ['ImageEditor','Image editor','Compare the original with your edits before exporting a copy.'],
    ['General','General settings','Choose how Miracle starts and customize your drag shortcuts.'],
    ['Formats','Wheel formats','Pick the formats that appear when you drag each kind of file.'],
    ['Folders','Output folders','Save results beside the original or set a destination for each file type.']
  ];
  const viewer = document.querySelector('#viewer');
  const hero = document.querySelector('#feature');
  const picker = document.querySelector('.picker');
  const shots = document.querySelector('.shots');
  const path = i => 'assets/screens/' + screens[i][0] + '.png';
  let active = 0, enlarged = 0;
  const screen = hero.parentNode;
  const animate = (image, direction) => {
    if (motionPaused) return;
    image.getAnimations().forEach(animation => animation.cancel());
    image.animate([
      { opacity: .45, transform: 'translateX(' + direction * 14 + 'px) scale(.985)' },
      { opacity: 1, transform: 'none' }
    ], { duration: 330, easing: 'cubic-bezier(.2,.8,.25,1)' });
  };
  let timer, visible = false, touching = false;
  function schedule() {
    clearTimeout(timer);
    if (motionPaused || !visible || touching || document.hidden || viewer.open) return;
    timer = setTimeout(() => show(active + 1), 5000);
  }
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    schedule();
  }).observe(screen);
  document.addEventListener('visibilitychange', schedule);
  document.addEventListener('miracle-motion-change', schedule);
  viewer.addEventListener('close', schedule);

  function show(i) {
    schedule();
    if (active === i) return;
    screen.querySelector('.outgoing')?.remove();
    const previous = !motionPaused && hero.complete && hero.naturalWidth ? hero.cloneNode(false) : null;
    if (previous) {
      previous.removeAttribute('id');
      previous.className = 'outgoing';
      previous.setAttribute('aria-hidden', 'true');
      hero.after(previous);
    }
    active = (i + 4) % 4;
    hero.src = path(active);
    hero.alt = screens[active][2];
    hero.parentNode.dataset.view = active;
    [...picker.children].forEach((button,k) => button.setAttribute('aria-pressed',k === active));
    if (previous) {
      // Keep the last frame visible while the new screenshot decodes.
      hero.decode().then(() => {
        if (!previous.isConnected) return;
        const fade = previous.animate([{opacity:1}, {opacity:0}], {
          duration:550, easing:'ease-in-out', fill:'forwards'
        });
        fade.onfinish = () => previous.remove();
      }).catch(() => previous.remove());
    }
  }
  function inspect(i) {
    const direction = Math.sign(i - enlarged);
    enlarged = (i + screens.length) % screens.length;
    const [,title,caption] = screens[enlarged];
    const image = viewer.querySelector('img');
    image.src = path(enlarged);
    image.alt = caption;
    viewer.querySelector('span').textContent = title + ' · ' + (enlarged + 1) + ' / ' + screens.length;
    if (!viewer.open) viewer.showModal();
    else animate(image, direction);
    schedule();
  }
  screens.forEach(([,title,caption],i) => {
    if (i < 4) {
      const button = document.createElement('button');
      button.textContent = title;
      button.setAttribute('aria-pressed', i === 0);
      button.onclick = () => show(i);
      picker.append(button);
    }
    if (i < 1) return;
    const item = document.createElement('article');
    item.innerHTML = '<button data-view="'+i+'" aria-label="Enlarge '+title+'"><img loading="lazy" alt="'+title+'" src="'+path(i)+'"><span aria-hidden="true">⤢</span></button><h3>'+title+'</h3><p>'+caption+'</p>';
    shots.append(item);
  });
  document.querySelectorAll('[data-view]').forEach(button => {
    button.onclick = () => inspect(Number(button.dataset.view));
  });
  function step(delta) {
    if (viewer.open) inspect(enlarged + delta);
    else show(active + delta);
  }
  document.querySelectorAll('.prev,.next').forEach(button => {
    button.onclick = () => step(button.classList.contains('next') ? 1 : -1);
  });
  // Keep vertical scrolling native when a gesture starts on a screenshot.
  for (const surface of [screen, viewer.querySelector('img')]) {
    let start;
    surface.addEventListener('touchstart', e => {
      touching = true;
      schedule();
      start = e.touches.length === 1 ? e.touches[0] : null;
    }, {passive:true});
    const finishTouch = e => {
      touching = e.touches.length > 0;
      schedule();
    };
    surface.addEventListener('touchcancel', finishTouch);
    surface.addEventListener('touchend', e => {
      finishTouch(e);
      if (!start) return;
      const dx = e.changedTouches[0].clientX - start.clientX;
      const dy = e.changedTouches[0].clientY - start.clientY;
      start = null;
      if (Math.abs(dx) < 42 || Math.abs(dx) < 1.5 * Math.abs(dy)) return;
      if (e.cancelable) e.preventDefault();
      step(dx < 0 ? 1 : -1);
    }, {passive:false});
  }
  document.addEventListener('keydown',event => {
    if (!viewer.open && !event.target.closest('.showcase,.picker')) return;
    if (event.key === 'ArrowLeft') step(-1);
    if (event.key === 'ArrowRight') step(1);
  });
  viewer.querySelector('#close-view').onclick = () => viewer.close();
  viewer.onclick = event => { if (event.target === viewer) viewer.close(); };
})();
