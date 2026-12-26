const reduceMotion=matchMedia('(prefers-reduced-motion: reduce)');
const motionToggle=document.querySelector('.motion-toggle');
let motionPaused=reduceMotion.matches;
let motionOverride=false;
function syncMotion(){document.body.classList.toggle('motion-paused',motionPaused);motionToggle.setAttribute('aria-pressed',String(!motionPaused));motionToggle.setAttribute('aria-label',motionPaused?'Enable motion':'Pause motion');motionToggle.innerHTML=(motionPaused?'▶':'Ⅱ')+' <span>Motion '+(motionPaused?'off':'on')+'</span>';if(motionPaused)document.getAnimations().forEach(a=>a.cancel());document.dispatchEvent(new Event('miracle-motion-change'));}
motionToggle.addEventListener('click',()=>{motionOverride=true;motionPaused=!motionPaused;syncMotion()});
reduceMotion.addEventListener('change',()=>{if(!motionOverride){motionPaused=reduceMotion.matches;syncMotion()}});
syncMotion();
const demo=document.getElementById('conversion-demo');
const families={images:{symbol:'▧',caption:'A NEW LOOK FOR EVERY IMAGE.',formats:'JPG <span>↔</span> PNG <span>↔</span> WebP<br>HEIC <span>·</span> TIFF <span>·</span> AVIF',note:'Export to BMP or PDF too. SVG is supported as an input for selected files.'},audio:{symbol:'♫',caption:'SAME SOUND. DIFFERENT SHAPE.',formats:'MP3 <span>·</span> M4A <span>·</span> WAV<br>FLAC <span>·</span> OGG <span>·</span> Opus <span>·</span> AIFF',note:'Convert audio locally with bundled FFmpeg. WMA export works on Mac and Windows.'},video:{symbol:'▷',caption:'LET THE NEXT FRAME BEGIN.',formats:'MP4 <span>·</span> MOV <span>·</span> MKV<br>WebM <span>·</span> GIF',note:'Export AVI and WMV on Mac and Windows. Extract MP3 from videos that have an audio track.'},documents:{symbol:'≡',caption:'WORDS THAT GO PLACES.',formats:'DOCX <span>·</span> TXT <span>·</span> Markdown<br>EPUB <span>·</span> PDF <span>·</span> Pages',note:'Mac 1.7.5 exports PDF pages as vector SVG or fixed-layout EPUB. Native Pages export requires Apple Pages and Automation permission.'},more:{symbol:'✳',caption:'A FEW MORE TRICKS IN THE FILE.',formats:'Slides <span>·</span> Spreadsheets<br>Subtitles <span>·</span> Archives',note:'Explore slide exports, spreadsheet formats, SRT/VTT subtitles, and archive packaging. See GitHub for current coverage.'}};
const tabs=[...document.querySelectorAll('[data-family]')];
function selectTab(tab){document.getElementById('format-panel').getAnimations().forEach(a=>a.cancel());if(!motionPaused)document.getElementById('format-panel').animate([{opacity:.3,transform:'translateY(8px)'},{opacity:1,transform:'translateY(0)'}],{duration:300,easing:'ease-out'});tabs.forEach(t=>{t.setAttribute('aria-selected',String(t===tab));t.tabIndex=t===tab?0:-1});const f=families[tab.dataset.family];document.querySelector('.format-symbol').textContent=f.symbol;document.getElementById('family-caption').textContent=f.caption;document.getElementById('family-formats').innerHTML=f.formats;document.getElementById('family-note').textContent=f.note;document.getElementById('format-panel').setAttribute('aria-labelledby',tab.id)}
tabs.forEach((tab,index)=>{tab.id=`tab-${tab.dataset.family}`;tab.setAttribute('aria-controls','format-panel');tab.tabIndex=index===0?0:-1;tab.addEventListener('click',()=>selectTab(tab));tab.addEventListener('keydown',e=>{let next;if(e.key==='ArrowRight')next=(index+1)%tabs.length;if(e.key==='ArrowLeft')next=(index+tabs.length-1)%tabs.length;if(e.key==='Home')next=0;if(e.key==='End')next=tabs.length-1;if(next!==undefined){e.preventDefault();selectTab(tabs[next]);tabs[next].focus()}})});selectTab(tabs[0]);

function positionPreview(){
  const travel = demo.getBoundingClientRect().top / innerHeight;
  demo.style.setProperty('--tilt', motionPaused || demo.matches(":focus-within") ? '0deg' : Math.max(0, travel - .36)*24+'deg');
}
window.addEventListener('scroll',positionPreview,{passive:true});
window.addEventListener('resize',positionPreview);
motionToggle.addEventListener('click',positionPreview);
reduceMotion.addEventListener('change',positionPreview);
positionPreview();
