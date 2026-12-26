// A flowing point field behind the live wheel.
(() => {
 const canvas=document.getElementById('sky'),ctx=canvas.getContext('2d');
 let frame,visible=true,last=0,w,h;
 function draw(t){
   ctx.clearRect(0,0,w,h);
   let seed=19;
   const random=()=> (seed=seed*16807%2147483647)/2147483647;
   for(let i=0;i<w*.29;i++){
     ctx.fillStyle='rgba(196,211,255,'+random()*.55+')';
     ctx.fillRect(random()*w,random()*h,1.2,1.2);
   }
   for(let j=0;j<54;j++){
     const v=j/54;
     ctx.fillStyle='rgba(108,143,255,'+(.2+.6*Math.pow(1-v,3))+')';

     for(let x=0;x<w;x+=5){
       const u=x/w;
       const y=h*(w<760?.61:.81)-w*.15*u + Math.min(w,1300)*(.105*v+.065*Math.sin(u*6.6+v*2.9+t*.00028)+.032*Math.sin(10*u-2*v+t*.0002));
       ctx.fillRect(x,y,1.55,1.55);
     }

   }
 }
 function animate(t){
   if(t-last>32){draw(t);last=t}
   if(visible&&!motionPaused) frame=requestAnimationFrame(animate);
 }
 function refresh(){
   cancelAnimationFrame(frame);
   w=canvas.clientWidth;h=canvas.clientHeight;
   const ratio=Math.min(devicePixelRatio,2);
   canvas.width=w*ratio;canvas.height=h*ratio;ctx.scale(ratio,ratio);
   draw(0);if(visible&&!motionPaused) frame=requestAnimationFrame(animate);
 }
 new IntersectionObserver(([entry])=>{visible=entry.isIntersecting;refresh()}).observe(canvas);
 new ResizeObserver(refresh).observe(canvas);
 document.addEventListener('miracle-motion-change',refresh);
})();
