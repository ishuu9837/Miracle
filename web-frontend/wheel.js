// Single-file presets from FileCategory.resolve and CapabilityRegistry.shiftWheel.
const wheelSamples = {
  Images: ['sunset','png jpg jpeg webp heic heif tif tiff avif svg bmp dng cr2 cr3 nef arw raf orf rw2 pef srw nrw','png webp heic tiff avif bmp pdf','jpg'],
  Video: ['weekend','mov mp4 mkv webm avi wmv gif m4v','mp4 mkv webm avi wmv gif mp3','mov'],
  Audio: ['voice-note','mp3 m4a wav flac ogg opus aiff aif wma','m4a wav flac ogg opus aiff wma','mp3'],
  PDF: ['portfolio','pdf','docx pages pptx xlsx jpg png svg epub txt md'],
  Documents: ['draft','docx pages md markdown txt rtf rtfd textclipping','pages pdf txt md html epub png jpg','docx'],
  Slides: ['pitch','pptx ppt','jpg png pdf'],
  Spreadsheets: ['budget','xlsx xls ods csv tsv','ods csv tsv pdf','xlsx'],
  EPUB: ['chapter','epub','pdf docx pages txt md html'],
  Subtitles: ['captions','srt vtt','vtt txt','srt'],
  Archives: ['project','zip tar gz gzip tgz rar','tar gz','zip']
};
const wheelIcons = {
  Images:'M2 6Q2 4 4 4H20Q22 4 22 6V18Q22 20 20 20H4Q2 20 2 18Z M3 17L9 11L14 16L17 13L22 18 M16 9a1.5 1.5 0 1 0 3 0a1.5 1.5 0 1 0 -3 0',
  Audio:'M2 10v4M6 6v12M10 2v20M14 7v10M18 5v14M22 10v4',
  Video:'M2 4H22V20H2Z M6 4V20M18 4V20M2 9H6M2 15H6M18 9H22M18 15H22M6 12H18',
  Archives:'M2 4H22V8H2Z M4 8V20H20V8M10 12H14',
  Documents:'M6 2H14L19 7V22H6Z M14 2V7H19'
};
function wheelIcon(family){
  return `<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linejoin="round" stroke-linecap="round" aria-hidden="true"><path d="${wheelIcons[family] || wheelIcons.Documents}"/></svg>`;
}

// WheelSector.swift, using the default PresetStyle radii and corner insets.
const fileTools = {
  Images:['Compress','Metadata','Edit','Annotate','Add BG','Crop','Resize','Redact'],
  Video:['Compress','Metadata','Mute','Trim','Crop','Speed','Snapshot','Split','Redact'],
  Audio:['Compress','Metadata','Normalize','Visualize','Trim','Channels','Bleep'],
  PDF:['Compress','Metadata','Edit','Split','Organize','PDF/A-2b'],
  Archives:['Extract']
};
function macWheel(family,ext,illustration=false,tools=false){
  const source = ({heif:'heic',jpeg:'jpg',tif:'tiff',aif:'aiff',markdown:'md',gzip:'gz',tgz:'gz'})[ext] || ext;
  const [, , formats, alternate] = wheelSamples[family];
  const targets = tools ? fileTools[family] : formats.split(' ').map(f=>f===source ? alternate : f);
  const step = 2*Math.PI/targets.length;
  const point = (r,a) => [172+r*Math.cos(a),172+r*Math.sin(a)];
  const inner=66, outer=164, corner=17;
  const oi=corner/outer, ii=corner/inner;
  const interactive = label => illustration ? '' : `role="button" tabindex="0" aria-label="${label}"`;
  const sectors = targets.map((format,i)=>{
    const angle = i*step-Math.PI/2;
    const a=angle-step/2+.018, b=angle+step/2-.018;
    const path = `M${point(outer,a+oi)} A164 164 0 ${targets.length===1?1:0} 1 ${point(outer,b-oi)}
      Q${point(outer,b)} ${point(outer-corner,b)} L${point(inner+corner,b)}
      Q${point(inner,b)} ${point(inner,b-ii)} A66 66 0 ${targets.length===1?1:0} 0 ${point(inner,a+ii)}
      Q${point(inner,a)} ${point(inner+corner,a)} L${point(outer-corner,a)}
      Q${point(outer,a)} ${point(outer,a+oi)}Z`;
    const [x,y]=point(115,angle);
    const label=format==='gz'?'GZIP':format.toUpperCase();
    const disabled=source==='gif' && format==='mp3';
    return `<g class="slice${illustration && !i?' hot':''}" data-target="${format}" ${interactive(label)} aria-disabled="${disabled}">
      <path class="surface" d="${path}"/>
      <g transform="translate(${x} ${y})"><text y="4">${label}</text></g>
    </g>`;
  }).join('');
  return `<svg class="mac-wheel${tools?" tools-wheel":""}" viewBox="0 0 344 344" aria-label="${tools?"Command":"Shift"} wheel">
    ${sectors}<g class="hub" ${interactive('Cancel')}><circle cx="172" cy="172" r="59" fill="#0b1025"/>
    <image href="assets/app-icon.png?v=175" x="126" y="126" width="92" height="92"/></g></svg>`;
}

(() => {
  const family=document.querySelector('#sample-family');
  const ext=document.querySelector('#sample-ext');
  const wheel=document.querySelector('#sample-wheel');
  const file=document.querySelector('#sample-file');
  const result=document.querySelector('#sample-result');
  const name=document.querySelector('#sample-name');
  let drag, selected, timer;
  let tools=false, hint;
  const modes=document.querySelector('#mode-switch');
  const chooseMode=enabled=>{
    tools=enabled && !!fileTools[family.value];
    render();
  };
  modes.children[0].onclick=()=>chooseMode(false);
  modes.children[1].onclick=()=>chooseMode(true);
  function reset(message=hint){
    clearTimeout(timer);
    selected?.classList.remove('hot');
    selected=null;
    result.textContent=message;
  }
  function select(slice){
    if(selected===slice) return;
    reset();
    selected=slice;
    if(!slice) return;
    slice.classList.add('hot');
    result.textContent=slice.getAttribute('aria-disabled')==='true' ? 'GIF has no audio track for MP3.' :
      slice.dataset.target==='pages' ? 'Pages requires Apple Pages and Automation permission.' :
      ext.value.toUpperCase()+' → '+slice.querySelector('text').textContent;
  }
  function play(slice){
    if(!slice) return reset('Cancelled. Try another format.');
    select(slice);
    if(slice.getAttribute('aria-disabled')==='true') return;
    clearTimeout(timer);
    if(tools){
      result.textContent='Preview · '+slice.dataset.target+' on '+name.textContent;
      return;
    }
    const output=wheelSamples[family.value][0]+'.'+slice.dataset.target;
    result.textContent='Previewing '+output+'…';
    timer=setTimeout(()=>{
      result.textContent='Preview: '+output+(slice.dataset.target==='pages'?' · Requires Pages and Automation permission.':'');
    },motionPaused ? 0 : 420);
  }
  function render(){
    const type=family.value;
    modes.hidden=!fileTools[type];
    if(modes.hidden) tools=false;
    Array.from(modes.children).forEach((button,i)=>button.setAttribute('aria-pressed',String(i===Number(tools))));
    file.querySelector('kbd').textContent=tools?'⌘ Command':'⇧ Shift';
    document.querySelector('.sim-input h2').textContent=tools?'Try the Command wheel':'Try the Shift wheel';
    document.querySelector('.sim-input p').textContent=tools?'Drag the sample, tap Command, then drop it on a tool. Or tap a slice to preview.':'Drag the sample, tap Shift, then drop it on a format. Or tap a slice to preview.';
    hint=tools?'Choose a tool or drag the sample.':'Choose a format or drag the sample.';
    reset();
    name.textContent=wheelSamples[type][0]+'.'+ext.value;
    document.querySelector('#sample-symbol').innerHTML=wheelIcon(type);
    wheel.innerHTML=macWheel(type,ext.value,false,tools);
    select(wheel.querySelectorAll('.slice')[type==='Images' && !tools ? 1 : 0]);
    if(!motionPaused) wheel.animate([{opacity:.35,transform:'scale(.92)'},{opacity:1,transform:'scale(1)'}],{duration:220,easing:'ease-out'});
  }
  function populate(){
    ext.replaceChildren(...wheelSamples[family.value][1].split(' ').map(f=>new Option(f.toUpperCase(),f)));
    ext.disabled=ext.options.length===1;
    render();
  }
  for(const type of Object.keys(wheelSamples)) family.add(new Option(type,type));
  family.onchange=populate;
  ext.onchange=render;
  populate();

  // Hit-test painted paths at release, including on touch with pointer capture.
  function hit(e){return document.elementFromPoint(e.clientX,e.clientY)?.closest('#sample-wheel .slice') || null;}
  function move(e){
    if(!drag || drag.id!==e.pointerId) return;
    const dx=e.clientX-drag.x,dy=e.clientY-drag.y;
    if(!drag.moved && Math.hypot(dx,dy)<5) return;
    drag.moved=true;
    drag.ghost.style.transform=`translate(${e.clientX+12}px,${e.clientY+12}px)`;
    if(drag.open) select(hit(e));
  }
  function finish(e,cancel=false){
    if(!drag || (e && e.pointerId!==drag.id)) return;
    const current=drag;
    if(current.moved) file.dataset.moved='1';
    else delete file.dataset.moved;
    drag=null;
    wheel.classList.remove("await-shift");
    current.ghost.remove();
    if(file.hasPointerCapture(current.id)) file.releasePointerCapture(current.id);
    if(!cancel && current.moved && !current.open) reset(tools?'Tap Command while dragging to open the tools.':'Tap Shift while dragging to open the wheel.');
    else if(cancel || current.moved) play(cancel ? null : hit(e));
    else wheel.querySelector('.slice').focus();
  }
  file.onpointerdown=e=>{
    if(drag || e.button!==0 || !e.isPrimary) return;
    reset(tools?'Tap Command while dragging to open the tools.':'Tap Shift, then release on a format.');
    const ghost=document.createElement('span');
    ghost.className='sim-ghost';
    ghost.textContent=name.textContent;
    document.body.append(ghost);
    drag={id:e.pointerId,x:e.clientX,y:e.clientY,ghost,open:(tools?e.metaKey:e.shiftKey) || e.pointerType!=='mouse'};
    wheel.classList.toggle('await-shift',!drag.open);
    reset();
    if(drag.open) result.textContent=tools?'Drop on a tool.':'Drop on a format.';
    file.setPointerCapture(e.pointerId);
  };
  file.onpointermove=move;
  file.onpointerup=e=>finish(e);
  file.onpointercancel=file.onlostpointercapture=e=>finish(e,true);
  window.addEventListener('blur',()=>finish(null,true));
  file.onclick=e=>{if(!e.detail || !file.dataset.moved) wheel.querySelector('.slice').focus();};
  wheel.onpointerover=e=>{if(!drag && e.target.closest('.slice')) select(e.target.closest('.slice'));};
  wheel.onfocusin=e=>select(e.target.closest('.slice'));
  wheel.onclick=e=>{
    if(e.target.closest('.hub')) play(null);
    else if(e.target.closest('.slice')) play(e.target.closest('.slice'));
  };
  document.addEventListener('keydown',e=>{
    if(!drag && !demo.contains(e.target)) return;
    if(e.key==='Escape') return drag ? finish(null,true) : play(null);
    if((e.key==='Shift' || (e.key==='Meta' && fileTools[family.value])) && !e.repeat){
      if((drag || e.target===file) && tools!==(e.key==='Meta')) chooseMode(e.key==='Meta');
      if(drag){
        drag.open=true;
        wheel.classList.remove('await-shift');
        reset(tools?"Drop on a tool.":"Wheel open. Drop on a format.");
        if(!motionPaused) wheel.animate([{opacity:.35},{opacity:1}],180);
      }else if(e.target===file) wheel.querySelector('.slice').focus();
    }
    if(!wheel.contains(e.target)) return;
    const items=[...wheel.querySelectorAll('.slice')];
    if(['ArrowLeft','ArrowRight','ArrowDown','ArrowUp'].includes(e.key)){
      e.preventDefault();
      const delta=['ArrowLeft','ArrowUp'].includes(e.key)?-1:1;
      items[(items.indexOf(e.target)+delta+items.length)%items.length].focus();
    }else if(e.key==='Enter'||e.key===' '){
      e.preventDefault();
      play(e.target.closest('.slice'));
    }
  });
})();
