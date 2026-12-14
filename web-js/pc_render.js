/* ===== 点棋 H5 · 棋盘渲染（Canvas 2D） ===== */
const PAD=0.75, EDGE_MARGIN=58;

function colorOf(hex,fallback=MUTED){
  if(typeof hex!=='string')return fallback;
  let h=hex.trim();if(h.length===6)h='#'+h;
  return /^#[0-9a-fA-F]{6}$/.test(h)?h:fallback;
}
function rgba(hex,a){const h=colorOf(hex,'#000000');const n=parseInt(h.slice(1),16);
  return `rgba(${(n>>16)&255},${(n>>8)&255},${n&255},${a})`;}
function mixColor(hex1,hex2,t){
  const a=colorOf(hex1),b=colorOf(hex2);
  const pa=parseInt(a.slice(1),16),pb=parseInt(b.slice(1),16);
  const r=Math.round(((pa>>16)&255)*(1-t)+((pb>>16)&255)*t);
  const g=Math.round(((pa>>8)&255)*(1-t)+((pb>>8)&255)*t);
  const bl=Math.round((pa&255)*(1-t)+(pb&255)*t);
  return `rgb(${r},${g},${bl})`;
}

class BoardCanvas{
  constructor(canvas,opts={}){
    this.canvas=canvas;this.ctx=canvas.getContext('2d');
    this.opts=Object.assign({labels:true,interactive:true,stoneSize:1,background:true},opts);
    this.geom=null;this.stones=[];this.hoverId=-1;this.selectedId=-1;
    this.forbidden={};this.noQi={};this.scope={};this.koPoints={};
    this.centerMarks={};this.pointMarks={};this.pointLabels={};this.arrows=[];this.ghost={};
    this.inspectGroup={};this.libCounts={};this.lastMove=null;this.showLibs=false;this.showKo=false;
    this.scale=1;this.ox=0;this.oy=0;this.fitScale=1;this.drag=null;this._raf=0;
    this._onHover=opts.onHover||null;this._onClick=opts.onClick||null;this._onRight=opts.onRight||null;
    this._resize=new ResizeObserver(()=>{this.fit();this.draw();});
    this._resize.observe(canvas.parentElement||canvas);
    this._bind();
    this._lastSize=null;
    this._fitW=-1;this._fitH=-1;
  }
  destroy(){this._resize.disconnect();}
  _bind(){
    const c=this.canvas;
    c.addEventListener('pointerdown',e=>{
      if(!this.opts.interactive)return;
      if(e.button===2){e.preventDefault();const id=this.pick(e);if(id>=0&&this._onRight)this._onRight(id);return;}
      if(e.button!==0)return;
      this.drag={x:e.offsetX,y:e.offsetY,ox:this.ox,oy:this.oy,moved:false};
      c.setPointerCapture&&c.setPointerCapture(e.pointerId);
    });
    c.addEventListener('pointermove',e=>{
      if(!this.opts.interactive)return;
      if(this.drag){
        const dx=e.offsetX-this.drag.x,dy=e.offsetY-this.drag.y;
        if(!this.drag.moved&&Math.hypot(dx,dy)>5)this.drag.moved=true;
        if(this.drag.moved){this.ox=this.drag.ox+dx;this.oy=this.drag.oy+dy;this.draw();}
        return;
      }
      const id=this.pick(e);
      if(id!==this.hoverId){this.hoverId=id;if(this._onHover)this._onHover(id);this.draw();}
    });
    const end=e=>{
      if(!this.opts.interactive)return;
      if(this.drag){
        const moved=this.drag.moved;this.drag=null;
        if(!moved&&e.button===0){const id=this.pick(e);if(id>=0&&this._onClick)this._onClick(id);}
      }
    };
    c.addEventListener('pointerup',end);
    c.addEventListener('pointercancel',()=>{this.drag=null;});
    c.addEventListener('pointerleave',()=>{if(this.hoverId!==-1){this.hoverId=-1;if(this._onHover)this._onHover(-1);this.draw();}});
    c.addEventListener('contextmenu',e=>e.preventDefault());
    c.addEventListener('wheel',e=>{
      if(!this.opts.interactive)return;
      e.preventDefault();
      this.zoomAt(e.offsetX,e.offsetY,e.deltaY<0?1.12:0.89);
    },{passive:false});
  }
  setup(geom,{keepView=false}={}){
    this.geom=geom;this.stones=new Array(geom.points.length).fill(0);
    this.hoverId=-1;this.selectedId=-1;this.forbidden={};this.noQi={};this.scope={};this.koPoints={};
    this.centerMarks={};this.pointMarks={};this.pointLabels={};this.arrows=[];this.ghost={};
    this.inspectGroup={};this.libCounts={};this.lastMove=null;this.showLibs=false;this.showKo=false;
    this._fitW=-1;this._fitH=-1;
    if(!keepView)this.fit();
    this.draw();
  }
  resize(){
    const parent=this.canvas.parentElement;
    const w=Math.max(20,parent.clientWidth),h=Math.max(20,parent.clientHeight);
    if(this.canvas.width!==Math.round(w*devicePixelRatio)||this.canvas.height!==Math.round(h*devicePixelRatio)){
      this.canvas.width=Math.round(w*devicePixelRatio);this.canvas.height=Math.round(h*devicePixelRatio);
    }
    return {w,h};
  }
  fit(){
    if(!this.geom)return;
    const {w,h}=this.resize();if(w<40||h<40)return;
    let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity;
    for(const p of this.geom.points){minX=Math.min(minX,p.x);maxX=Math.max(maxX,p.x);minY=Math.min(minY,p.y);maxY=Math.max(maxY,p.y);}
    const bw=Math.max(maxX-minX,1e-6)+PAD*2,bh=Math.max(maxY-minY,1e-6)+PAD*2;
    const margin=clampf(Math.min(w,h)*0.07,10,EDGE_MARGIN);
    const availW=Math.max(w-margin*2,24),availH=Math.max(h-margin*2,24);
    this.scale=Math.max(Math.min(availW/bw,availH/bh),1);
    this.fitScale=this.scale;
    this.ox=w/2-(minX+maxX)/2*this.scale;
    this.oy=h/2+(minY+maxY)/2*this.scale;
    this._fitW=w;this._fitH=h;
  }
  ensureFit(){
    if(!this.geom)return;
    const parent=this.canvas.parentElement;
    if(!parent)return;
    if(Math.abs(parent.clientWidth-this._fitW)>1||Math.abs(parent.clientHeight-this._fitH)>1)this.fit();
  }
  toScreen(x,y){return {x:this.ox+x*this.scale,y:this.oy-y*this.scale};}
  toWorld(sx,sy){return {x:(sx-this.ox)/this.scale,y:(this.oy-sy)/this.scale};}
  pick(e){
    if(!this.geom)return -1;
    const w=this.toWorld(e.offsetX,e.offsetY);let best=-1,bestD=Infinity;
    for(const p of this.geom.points){const d=(p.x-w.x)**2+(p.y-w.y)**2;if(d<bestD){bestD=d;best=p.id;}}
    const r=Math.max(0.46,7/this.scale);
    return bestD<=r*r?best:-1;
  }
  zoomAt(x,y,factor){
    const w=this.toWorld(x,y);
    this.scale=clampf(this.scale*factor,Math.max(this.fitScale*0.75,2),220);
    this.ox=x-w.x*this.scale;this.oy=y+w.y*this.scale;this.draw();
  }
  schedule(){if(this._raf)return;this._raf=requestAnimationFrame(()=>{this._raf=0;this.draw();});}
  draw(){
    if(!this.geom)return;
    const {w,h}=this.resize();this.ensureFit();
    const ctx=this.ctx,dpr=devicePixelRatio||1;
    ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);
    const s=this.scale,stoneR=Math.max(0.46*s,2),pts=this.geom.points;
    let lineW=clampf(0.035*s,0.8,1.9);if(this.geom.type==='square')lineW=1;
    let minX=Infinity,maxX=-Infinity,minY=Infinity,maxY=-Infinity;
    for(const p of pts){minX=Math.min(minX,p.x);maxX=Math.max(maxX,p.x);minY=Math.min(minY,p.y);maxY=Math.max(maxY,p.y);}
    const tl=this.toScreen(minX-PAD,maxY+PAD),br=this.toScreen(maxX+PAD,minY-PAD);
    if(this.opts.background!==false){
      ctx.fillStyle=BOARD_BG;ctx.fillRect(tl.x,tl.y,br.x-tl.x,br.y-tl.y);
      ctx.strokeStyle=BOARD_FRAME;ctx.lineWidth=2;ctx.strokeRect(tl.x,tl.y,br.x-tl.x,br.y-tl.y);
    }
    for(const sk in this.scope){const p=pts[+sk];if(!p)continue;const c=this.toScreen(p.x,p.y);ctx.beginPath();ctx.arc(c.x,c.y,stoneR*0.85,0,Math.PI*2);ctx.fillStyle='rgba(46,107,94,.14)';ctx.fill();}
    ctx.beginPath();
    for(const [a,b] of this.geom.edges){const p=pts[a],q=pts[b];ctx.moveTo(this.ox+p.x*s,this.oy-p.y*s);ctx.lineTo(this.ox+q.x*s,this.oy-q.y*s);}
    ctx.strokeStyle='rgba(77,66,46,.55)';ctx.lineWidth=lineW;ctx.stroke();
    if(this.geom.spokes&&this.geom.spokes.length){
      ctx.beginPath();
      for(const [a,b] of this.geom.spokes){const p=pts[a],q=pts[b];ctx.moveTo(this.ox+p.x*s,this.oy-p.y*s);ctx.lineTo(this.ox+q.x*s,this.oy-q.y*s);}
      ctx.strokeStyle='rgba(84,66,41,.6)';ctx.lineWidth=clampf(0.10*s,2,3.6);ctx.stroke();
    }else if(this.geom.guides&&this.geom.guides.length){
      ctx.beginPath();
      for(const g of this.geom.guides){ctx.moveTo(this.ox+g.x0*s,this.oy-g.y0*s);ctx.lineTo(this.ox+g.x1*s,this.oy-g.y1*s);}
      ctx.strokeStyle='rgba(84,66,41,.5)';ctx.lineWidth=clampf(0.09*s,1.9,3);ctx.stroke();
    }
    if(this.geom.type==='square'){
      const n=this.geom.size;
      const a=pts[0],b=pts[n-1],c=pts[(n-1)*n],d=pts[n*n-1];
      const A=this.toScreen(a.x,a.y),B=this.toScreen(b.x,b.y),C=this.toScreen(c.x,c.y),D=this.toScreen(d.x,d.y);
      ctx.strokeStyle='rgba(61,51,33,.8)';ctx.lineWidth=clampf(0.06*s,1.6,3);
      ctx.strokeRect(Math.min(A.x,C.x),Math.min(A.y,B.y),Math.abs(B.x-A.x),Math.abs(C.y-A.y));
      for(const st of starPoints(n)){const sp=pts[st];const p=this.toScreen(sp.x,sp.y);ctx.beginPath();ctx.arc(p.x,p.y,clampf(s*0.09,2,4.5),0,Math.PI*2);ctx.fillStyle='rgba(51,43,28,.9)';ctx.fill();}
      if(n%2===1){const c=(n-1)/2,p=this.toScreen(pts[c*n+c].x,pts[c*n+c].y);ctx.beginPath();ctx.arc(p.x,p.y,clampf(s*0.12,2.4,5.5),0,Math.PI*2);ctx.fillStyle='rgba(41,36,26,.9)';ctx.fill();}
      else{const c0=n/2-1,pa=this.toScreen(pts[c0*n+c0].x,pts[c0*n+c0].y),pd=this.toScreen(pts[(c0+1)*n+c0+1].x,pts[(c0+1)*n+c0+1].y);const rr=Math.max(2.6,Math.min(Math.abs(pd.x-pa.x),Math.abs(pd.y-pa.y))*0.30);this.marker((pa.x+pd.x)/2,(pa.y+pd.y)/2,rr,'star5','rgba(41,36,26,.9)',1);}
    }else if(this.geom.type==='triangle'){
      const p=this.toScreen(pts[0].x,pts[0].y);ctx.beginPath();ctx.arc(p.x,p.y,clampf(s*0.12,2.4,5.5),0,Math.PI*2);ctx.fillStyle='rgba(41,36,26,.9)';ctx.fill();
    }
    if(this.opts.labels&&s>7)this.drawLabels(stoneR);
    this.drawMarks(stoneR,pts);
    if(this.inspectGroup&&this.inspectGroup.stones&&this.inspectGroup.stones.length){
      for(const sid of this.inspectGroup.stones){const p=pts[sid];if(!p)continue;const c=this.toScreen(p.x,p.y);ctx.beginPath();ctx.arc(c.x,c.y,stoneR+2.5,0,Math.PI*2);ctx.strokeStyle='rgba(201,161,38,.95)';ctx.lineWidth=Math.max(1.4,s*0.035);ctx.stroke();}
      for(const lid of (this.inspectGroup.liberties||[])){const p=pts[lid];if(!p)continue;const c=this.toScreen(p.x,p.y);ctx.beginPath();ctx.arc(c.x,c.y,Math.max(2.4,stoneR*0.4),0,Math.PI*2);ctx.fillStyle='rgba(201,161,38,.9)';ctx.fill();}
    }
    for(let i=0;i<Math.min(this.stones.length,pts.length);i++){const v=this.stones[i];if(!v)continue;const p=pts[i];this.drawStone(this.toScreen(p.x,p.y),stoneR,v);}
    if(this.showLibs&&this.libCounts){
      const fs=clamp(Math.round(s*0.42),9,18);
      ctx.font=`${fs}px "Microsoft YaHei",sans-serif`;ctx.textAlign='center';ctx.textBaseline='middle';
      for(const k in this.libCounts){const i=+k;if(!this.stones[i]||!pts[i])continue;const p=this.toScreen(pts[i].x,pts[i].y);ctx.fillStyle=this.stones[i]===1?'rgba(255,255,255,.92)':'rgba(46,38,28,.85)';ctx.fillText(String(this.libCounts[k]),p.x,p.y);}
    }
    if(this.lastMove&&pts[this.lastMove.x]){
      const p=this.toScreen(pts[this.lastMove.x].x,pts[this.lastMove.x].y);
      ctx.beginPath();ctx.arc(p.x,p.y,stoneR*0.45,0,Math.PI*2);
      ctx.strokeStyle=this.lastMove.color===1?'rgba(201,161,38,1)':'rgba(179,59,59,1)';ctx.lineWidth=Math.max(1.4,stoneR*0.14);ctx.stroke();
    }
    if(this.hoverId>=0&&pts[this.hoverId]&&!this.stones[this.hoverId]&&this.ghost&&Object.keys(this.ghost).length){
      const p=pts[this.hoverId],c=this.toScreen(p.x,p.y);
      const ok=this.ghost.ok!==false;const border=ok?'rgba(46,107,94,.95)':'rgba(179,59,59,.95)';
      if(this.ghost.template){
        const gcol=colorOf(this.ghost.color,'#fff');
        for(const dirKey of (this.ghost.rays||[])){
          if(!DIRS[dirKey])continue;const dv=DIRS[dirKey];let k=1,last=c;
          while(true){const nx=(p.c??0)+dv[0]*k,ny=(p.r??0)+dv[1]*k;if(nx<0||ny<0||nx>=this.geom.size||ny>=this.geom.size)break;last=this.toScreen(nx,-ny);k++;}
          if(last!==c)this.dashed(c,last,rgba(gcol,0.55),Math.max(1.2,stoneR*0.1),stoneR*0.34,stoneR*0.24);
        }
        for(const gp of (this.ghost.points||[])){
          const nx=(p.c??0)+(gp.dx||0),ny=(p.r??0)+(gp.dy||0);
          if(nx<0||ny<0||nx>=this.geom.size||ny>=this.geom.size)continue;
          const np=this.toScreen(nx,-ny);ctx.beginPath();ctx.arc(np.x,np.y,stoneR*0.26,0,Math.PI*2);ctx.fillStyle=rgba(gcol,0.92);ctx.fill();
          ctx.beginPath();ctx.arc(np.x,np.y,stoneR*0.26,0,Math.PI*2);ctx.strokeStyle='rgba(255,255,255,.75)';ctx.lineWidth=Math.max(1,stoneR*0.07);ctx.stroke();
        }
        this.marker(c.x,c.y,stoneR*0.50,this.ghost.marker||'dot',rgba(gcol,0.95),1,colorOf(this.ghost.color2||gcol,gcol));
        ctx.beginPath();ctx.arc(c.x,c.y,stoneR+3,0,Math.PI*2);ctx.strokeStyle=border;ctx.lineWidth=2;ctx.stroke();
      }else{
        this.drawStone(c,stoneR,this.ghost.color||1,0.5);
        ctx.beginPath();ctx.arc(c.x,c.y,stoneR+3,0,Math.PI*2);ctx.strokeStyle=border;ctx.lineWidth=2;ctx.stroke();
      }
    }
  }
  starPoints(n){return starPoints(n);}
  drawLabels(stoneR){
    const n=this.geom.size,fs=clamp(Math.round(this.scale*0.34),9,13),col='rgba(61,54,38,.7)';
    const ctx=this.ctx;
    ctx.font=`${fs}px "Microsoft YaHei",sans-serif`;ctx.textAlign='center';ctx.textBaseline='middle';ctx.fillStyle=col;
    if(this.geom.type==='square'){
      if(this.scale<16)return;
      for(let c=0;c<n;c++){const p=this.geom.points[c];const q=this.toScreen(p.x,p.y);ctx.fillText(LETTERS[c],q.x,q.y-stoneR-8-fs*0.4);}
      for(let r=0;r<n;r++){const p=this.geom.points[r*n];const q=this.toScreen(p.x,p.y);ctx.fillText(String(r),q.x-stoneR-10-fs*0.7,q.y);}
    }else{
      if(this.scale<26)return;
      ctx.font=`${Math.round(fs*0.85)}px "Microsoft YaHei",sans-serif`;ctx.fillStyle='rgba(61,54,38,.55)';
      for(const p of this.geom.points){const q=this.toScreen(p.x,p.y);ctx.fillText(p.label,q.x,q.y-stoneR-6-fs*0.4);}
    }
  }
  drawMarks(stoneR,pts){
    const ctx=this.ctx;
    const artCenters={};
    for(const k in this.centerMarks){if(this.centerMarks[k].shape==='mountain')artCenters[k]=true;}
    for(const k in this.pointMarks){
      if(this.pointLabels[k]!==undefined)continue;const p=pts[+k];if(!p)continue;
      const c=this.toScreen(p.x,p.y),col=colorOf(this.pointMarks[k]);const rad=Math.max(stoneR*0.20,2.1);
      ctx.beginPath();ctx.arc(c.x,c.y,rad,0,Math.PI*2);ctx.fillStyle=rgba(col,0.8);ctx.fill();
      const lum=parseInt(col.slice(1,3),16)*0.299+parseInt(col.slice(3,5),16)*0.587+parseInt(col.slice(5,7),16)*0.114;
      if(lum>204){ctx.beginPath();ctx.arc(c.x,c.y,rad+0.6,0,Math.PI*2);ctx.strokeStyle='rgba(41,38,33,.6)';ctx.lineWidth=1;ctx.stroke();}
    }
    if(Object.keys(this.pointLabels).length){
      const lfs=clamp(Math.round(stoneR*0.85),9,15);
      ctx.font=`${lfs}px "Microsoft YaHei",sans-serif`;ctx.textAlign='center';ctx.textBaseline='middle';
      for(const k in this.pointLabels){const p=pts[+k];if(!p)continue;const c=this.toScreen(p.x,p.y);
        ctx.beginPath();ctx.arc(c.x,c.y,lfs*0.72,0,Math.PI*2);ctx.fillStyle='rgba(247,245,240,.92)';ctx.fill();
        ctx.fillStyle=INK;ctx.fillText(String(this.pointLabels[k]),c.x,c.y+0.5);}
    }
    for(const a of this.arrows){
      const p0=this.toScreen(a.x0,a.y0),p1=this.toScreen(a.x1,a.y1);const ac=rgba(a.color||GREEN,0.72);
      if(a.dash)this.dashed(p0,p1,ac,2);else{ctx.beginPath();ctx.moveTo(p0.x,p0.y);ctx.lineTo(p1.x,p1.y);ctx.strokeStyle=ac;ctx.lineWidth=2;ctx.stroke();}
      const dx=p1.x-p0.x,dy=p1.y-p0.y,len=Math.hypot(dx,dy);
      if(len>1){const ux=dx/len,uy=dy/len,nx=-uy,ny=ux,head=Math.min(len*0.4,11);
        ctx.beginPath();ctx.moveTo(p1.x,p1.y);ctx.lineTo(p1.x-ux*head+nx*head*0.45,p1.y-uy*head+ny*head*0.45);
        ctx.moveTo(p1.x,p1.y);ctx.lineTo(p1.x-ux*head-nx*head*0.45,p1.y-uy*head-ny*head*0.45);
        ctx.strokeStyle=ac;ctx.lineWidth=2;ctx.stroke();}
      if(a.label){const fs=clamp(Math.round(stoneR*0.62),10,14);ctx.font=`${fs}px "Microsoft YaHei",sans-serif`;ctx.textAlign='left';ctx.textBaseline='bottom';ctx.fillStyle=rgba(a.color||GREEN,0.95);ctx.fillText(a.label,p1.x+6,p1.y-4);}
    }
    for(const k in this.centerMarks){
      const p=pts[+k];if(!p)continue;const c=this.toScreen(p.x,p.y),m=this.centerMarks[k];
      this.marker(c.x,c.y,stoneR*0.48,m.shape||'dot',m.color,m.alpha??1,m.color2||m.color);
    }
    for(const k in this.forbidden){
      const p=pts[+k];if(!p)continue;const c=this.toScreen(p.x,p.y);
      if(artCenters[k])continue;
      if(this.centerMarks[k]){ctx.beginPath();ctx.arc(c.x,c.y,stoneR*0.84,0,Math.PI*2);ctx.strokeStyle='rgba(179,59,59,.75)';ctx.lineWidth=Math.max(1.2,stoneR*0.1);ctx.stroke();continue;}
      const r=stoneR*0.55;ctx.beginPath();ctx.arc(c.x,c.y,r,0,Math.PI*2);ctx.fillStyle='rgba(179,59,59,.9)';ctx.fill();
      ctx.beginPath();ctx.moveTo(c.x-r*.5,c.y-r*.5);ctx.lineTo(c.x+r*.5,c.y+r*.5);ctx.moveTo(c.x-r*.5,c.y+r*.5);ctx.lineTo(c.x+r*.5,c.y-r*.5);ctx.strokeStyle='rgba(255,255,255,.9)';ctx.lineWidth=1.6;ctx.stroke();
    }
    for(const k in this.noQi){
      if(artCenters[k])continue;const p=pts[+k];if(!p)continue;const c=this.toScreen(p.x,p.y);
      ctx.beginPath();ctx.arc(c.x,c.y,stoneR*0.6,0,Math.PI*2);ctx.strokeStyle='rgba(64,112,168,.9)';ctx.lineWidth=1.8;ctx.stroke();
      ctx.beginPath();ctx.arc(c.x,c.y,stoneR*0.18,0,Math.PI*2);ctx.fillStyle='rgba(64,112,168,.9)';ctx.fill();
    }
    if(this.showKo){for(const k in this.koPoints){const p=pts[+k];if(!p)continue;const c=this.toScreen(p.x,p.y);
      ctx.beginPath();ctx.arc(c.x,c.y,Math.max(stoneR*0.9,5),0,Math.PI*2);ctx.strokeStyle='rgba(201,161,38,.95)';ctx.lineWidth=1.8;ctx.stroke();}}
  }
  dashed(p0,p1,col,width,dash=7,gap=5){
    const ctx=this.ctx,dx=p1.x-p0.x,dy=p1.y-p0.y,total=Math.hypot(dx,dy);if(total<0.5)return;
    const ux=dx/total,uy=dy/total;let t=0;ctx.strokeStyle=col;ctx.lineWidth=width;ctx.beginPath();
    while(t<total){const e=Math.min(t+dash,total);ctx.moveTo(p0.x+ux*t,p0.y+uy*t);ctx.lineTo(p0.x+ux*e,p0.y+uy*e);t=e+gap;}
    ctx.stroke();
  }
  marker(cx,cy,r,shape,col,alpha=1,col2=null){
    const ctx=this.ctx;col2=col2||col;
    const cc=rgba(col,alpha),cc2=rgba(col2,alpha);const w=Math.max(1.6,r*0.22);
    const poly=(sides,rot=-Math.PI/2,rr=r)=>{ctx.beginPath();for(let i=0;i<sides;i++){const a=rot+i*Math.PI*2/sides;const x=cx+Math.cos(a)*rr,y=cy+Math.sin(a)*rr;if(i)ctx.lineTo(x,y);else ctx.moveTo(x,y);}ctx.closePath();};
    const star=(spikes,inner,rot=-Math.PI/2)=>{ctx.beginPath();for(let i=0;i<spikes*2;i++){const a=rot+Math.PI*i/spikes;const rr=i%2===0?r:r*inner;const x=cx+Math.cos(a)*rr,y=cy+Math.sin(a)*rr;if(i)ctx.lineTo(x,y);else ctx.moveTo(x,y);}ctx.closePath();};
    ctx.strokeStyle=cc;ctx.fillStyle=cc;ctx.lineWidth=w;ctx.lineCap='round';ctx.lineJoin='round';
    switch(shape){
      case 'ring':ctx.beginPath();ctx.arc(cx,cy,r,0,Math.PI*2);ctx.stroke();ctx.beginPath();ctx.arc(cx,cy,r*0.22,0,Math.PI*2);ctx.fill();break;
      case 'double_ring':ctx.beginPath();ctx.arc(cx,cy,r,0,Math.PI*2);ctx.stroke();ctx.beginPath();ctx.arc(cx,cy,r*0.62,0,Math.PI*2);ctx.stroke();break;
      case 'bullseye':ctx.beginPath();ctx.arc(cx,cy,r,0,Math.PI*2);ctx.stroke();ctx.beginPath();ctx.arc(cx,cy,r*0.55,0,Math.PI*2);ctx.stroke();ctx.beginPath();ctx.arc(cx,cy,r*0.16,0,Math.PI*2);ctx.fill();break;
      case 'square':ctx.fillRect(cx-r,cy-r,2*r,2*r);break;
      case 'square_ring':ctx.strokeRect(cx-r,cy-r,2*r,2*r);break;
      case 'diamond':poly(4);ctx.fill();break;
      case 'diamond_ring':poly(4);ctx.stroke();break;
      case 'triangle':poly(3);ctx.fill();break;
      case 'triangle_ring':poly(3);ctx.stroke();break;
      case 'triangle_down':poly(3,Math.PI/2);ctx.fill();break;
      case 'mountain':{
        const rr=r*1.28;poly(3,-Math.PI/2,rr);
        if(col2.toLowerCase()===col.toLowerCase()){ctx.fill();}
        else{const g=ctx.createLinearGradient(cx,cy-rr,cx,cy+rr*0.8);g.addColorStop(0,cc);g.addColorStop(1,cc2);ctx.fillStyle=g;ctx.fill();}
        break;}
      case 'star4':star(4,0.36);ctx.fill();break;
      case 'star5':star(5,0.45);ctx.fill();break;
      case 'star6':star(6,0.55);ctx.fill();break;
      case 'cross':ctx.beginPath();ctx.moveTo(cx-r,cy);ctx.lineTo(cx+r,cy);ctx.moveTo(cx,cy-r);ctx.lineTo(cx,cy+r);ctx.stroke();break;
      case 'x':{const d=r*0.78;ctx.beginPath();ctx.moveTo(cx-d,cy-d);ctx.lineTo(cx+d,cy+d);ctx.moveTo(cx-d,cy+d);ctx.lineTo(cx+d,cy-d);ctx.stroke();break;}
      case 'asterisk':for(let i=0;i<4;i++){const a=Math.PI*i/4,vx=Math.cos(a)*r,vy=Math.sin(a)*r;ctx.beginPath();ctx.moveTo(cx-vx,cy-vy);ctx.lineTo(cx+vx,cy+vy);ctx.stroke();}break;
      case 'chevron':ctx.beginPath();ctx.moveTo(cx-r*0.85,cy+r*0.45);ctx.lineTo(cx,cy-r*0.55);ctx.lineTo(cx+r*0.85,cy+r*0.45);ctx.strokeStyle=cc;ctx.lineWidth=Math.max(1.8,r*0.3);ctx.stroke();break;
      case 'bar_h':ctx.lineWidth=Math.max(2,r*0.34);ctx.beginPath();ctx.moveTo(cx-r,cy);ctx.lineTo(cx+r,cy);ctx.stroke();break;
      case 'bar_v':ctx.lineWidth=Math.max(2,r*0.34);ctx.beginPath();ctx.moveTo(cx,cy-r);ctx.lineTo(cx,cy+r);ctx.stroke();break;
      case 'bar_diag':ctx.lineWidth=Math.max(2,r*0.34);ctx.beginPath();ctx.moveTo(cx-r*.72,cy+r*.72);ctx.lineTo(cx+r*.72,cy-r*.72);ctx.stroke();break;
      case 'hash':for(const o of [-r*0.42,r*0.42]){ctx.beginPath();ctx.moveTo(cx-r,cy+o);ctx.lineTo(cx+r,cy+o);ctx.moveTo(cx+o,cy-r);ctx.lineTo(cx+o,cy+r);ctx.stroke();}break;
      case 'dot_square':ctx.strokeRect(cx-r,cy-r,2*r,2*r);ctx.beginPath();ctx.arc(cx,cy,r*0.26,0,Math.PI*2);ctx.fill();break;
      case 'dot_triangle':poly(3);ctx.stroke();ctx.beginPath();ctx.arc(cx,cy,r*0.24,0,Math.PI*2);ctx.fill();break;
      case 'circle_cross':ctx.beginPath();ctx.arc(cx,cy,r,0,Math.PI*2);ctx.stroke();ctx.beginPath();ctx.moveTo(cx-r*.55,cy);ctx.lineTo(cx+r*.55,cy);ctx.moveTo(cx,cy-r*.55);ctx.lineTo(cx,cy+r*.55);ctx.stroke();break;
      default:ctx.beginPath();ctx.arc(cx,cy,r,0,Math.PI*2);ctx.fill();
    }
  }
  drawStone(center,r,color,alpha=1){
    const ctx=this.ctx;
    ctx.beginPath();ctx.arc(center.x+r*0.10,center.y+r*0.16,r*1.02,0,Math.PI*2);ctx.fillStyle=`rgba(51,41,26,${0.20*alpha})`;ctx.fill();
    if(color===1){
      ctx.beginPath();ctx.arc(center.x,center.y,r,0,Math.PI*2);ctx.fillStyle=`rgba(38,43,51,${alpha})`;ctx.fill();
      ctx.beginPath();ctx.arc(center.x-r*0.30,center.y-r*0.34,r*0.42,0,Math.PI*2);ctx.fillStyle=`rgba(255,255,255,${0.16*alpha})`;ctx.fill();
      ctx.beginPath();ctx.arc(center.x,center.y,r,0,Math.PI*2);ctx.strokeStyle=`rgba(0,0,0,${0.5*alpha})`;ctx.lineWidth=1;ctx.stroke();
    }else{
      ctx.beginPath();ctx.arc(center.x,center.y,r,0,Math.PI*2);ctx.fillStyle=`rgba(247,245,240,${alpha})`;ctx.fill();
      ctx.beginPath();ctx.arc(center.x-r*0.30,center.y-r*0.34,r*0.40,0,Math.PI*2);ctx.fillStyle=`rgba(255,255,255,${0.75*alpha})`;ctx.fill();
      ctx.beginPath();ctx.arc(center.x,center.y,r,0,Math.PI*2);ctx.strokeStyle=`rgba(89,79,61,${0.55*alpha})`;ctx.lineWidth=1;ctx.stroke();
    }
  }
  drawMarkersForTemplate(t,cx=5,cy=5,geomSize=11){
    const geom=buildSquare(geomSize);
    this.setup(geom);
    this.opts.labels=false;
    const center=idxOf(cx,cy,geomSize);
    this.centerMarks[center]={color:t.color,color2:t.color2,shape:t.marker};
    if(t.controlMode==='pointToCenter'){
      t.points.forEach((p,i)=>{const x=cx+p.dx,y=cy+p.dy;if(!inBoard(x,y,geomSize))return;const id=idxOf(x,y,geomSize);this.pointMarks[id]=this.needColor(p.need);this.pointLabels[id]=String(i+1);});
    }else if(t.controlMode==='centerToPoint'){
      t.points.forEach((p,i)=>{const x=cx+p.dx,y=cy+p.dy;if(!inBoard(x,y,geomSize))return;const id=idxOf(x,y,geomSize);this.pointMarks[id]=this.resultColor(p.result);this.pointLabels[id]=String(i+1);});
    }else if(t.controlMode==='rayToCenter'||t.controlMode==='centerToRay'){
      for(const r of t.rays){const d=DIRS[r.dir];let k=1,lx=cx,ly=cy;
        while(inBoard(cx+d[0]*k,cy+d[1]*k,geomSize)){lx=cx+d[0]*k;ly=cy+d[1]*k;k++;}
        this.arrows.push({x0:cx,y0:-cy,x1:lx,y1:-ly,color:t.color,dash:true});}
    }
    this.draw();
  }
  needColor(n){return n==='own'?'#3f6fa8':n==='enemy'?'#b4552d':n==='any'?'#2f6b5e':'#8c8066';}
  resultColor(n){return n==='own'?'#3f6fa8':n==='enemy'?'#b4552d':n==='any'?'#2f6b5e':'#8c8066';}
}
function starPoints(n){
  if(n<9||n%2===0)return [];
  const coords=n===9?[2,4,6]:[3,(n-1)/2,n-4];
  const out=[];for(const r of coords)for(const c of coords)out.push(r*n+c);return out;
}
