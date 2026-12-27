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
  function show(i) {
    active = (i + 4) % 4;
    hero.src = path(active);
    hero.alt = screens[active][2];
    hero.parentNode.dataset.view = active;
    [...picker.children].forEach((button,k) => button.setAttribute('aria-pressed',k === active));
    if (!motionPaused) hero.animate([{opacity:.5},{opacity:1}],{duration:220});
  }
  function inspect(i) {
    enlarged = (i + screens.length) % screens.length;
    const [,title,caption] = screens[enlarged];
    const image = viewer.querySelector('img');
    image.src = path(enlarged);
    image.alt = caption;
    viewer.querySelector('span').textContent = title + ' · ' + (enlarged + 1) + ' / ' + screens.length;
    if (!viewer.open) viewer.showModal();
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
  document.addEventListener('keydown',event => {
    if (!viewer.open && !event.target.closest('.showcase,.picker')) return;
    if (event.key === 'ArrowLeft') step(-1);
    if (event.key === 'ArrowRight') step(1);
  });
  viewer.querySelector('#close-view').onclick = () => viewer.close();
  viewer.onclick = event => { if (event.target === viewer) viewer.close(); };
})();
