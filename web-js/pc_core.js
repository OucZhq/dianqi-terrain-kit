/* ===== 点棋 H5 · 核心：几何 / 地形规则 / 纯盘规则 / 内置数据 ===== */
const INK='#2b2720',MUTED='#7b7163',GREEN='#2f6b5e',GREEN_HI='#3a7f70',GREEN_LO='#285a4f',
  CLAY='#b4552d',GOLD='#c9a227',RED='#b23b3b',BLUE='#3f6fa8',LINE='#ded2bd',CARD='#fffcf6',
  PAPER='#f3ede1',BOARD_BG='#ece1c8',BOARD_FRAME='#c9b995';
const LETTERS='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvw';

const DIRS={up:[0,-1],down:[0,1],left:[-1,0],right:[1,0],
  upLeft:[-1,-1],upRight:[1,-1],downLeft:[-1,1],downRight:[1,1]};
const RAY_DIRS=['right','downRight','down','downLeft','left','upLeft','up','upRight'];
const DIR_LABELS={right:'右',downRight:'右下',down:'下',downLeft:'左下',left:'左',upLeft:'左上',up:'上',upRight:'右上'};
const CONTROL_MODES=['none','pointToCenter','centerToPoint','rayToCenter','centerToRay'];
const CONTROL_MODE_LABELS={none:'无控制',pointToCenter:'点集 → 中心',centerToPoint:'中心 → 点集',
  rayToCenter:'射线 → 中心',centerToRay:'中心 → 射线'};
const NEED_TYPES=['empty','own','enemy','any'];
const NEED_LABELS={empty:'无子',own:'己方子',enemy:'异方子',any:'任意子'};
const RESULT_LABELS={empty:'无子（禁落）',own:'己方子（只许己方）',enemy:'异方子（只许异方）',any:'任意子（不限）'};
const CMP_TYPES=['>=','<=','='];
const CONDITION_TYPES=['empty','own','enemy'];
const CUT_TYPES=['none','empty','own','enemy','anyStone'];
const CUT_LABELS={none:'无截取',empty:'无子点',own:'己方子',enemy:'异方子',anyStone:'任意子'};
const COND_LABELS={empty:'无子',own:'己方子',enemy:'异方子'};
const REVERSE_STATES=['none','own','enemy','any'];
const REVERSE_STATE_LABELS={none:'无子',own:'己方',enemy:'敌方',any:'任意子'};
const POINT_COMBINE_LABELS={OR:'任一满足（OR）',AND:'全部满足（AND）'};
const RAY_COMBINE_LABELS={OR:'射线之间：任一满足（OR）',AND:'射线之间：全部满足（AND）'};
const CONDITION_MODE_LABELS={allow:'匹配即可落子（允许）',forbid:'匹配则禁落（禁止）'};
const MAX_BOARD=49;
const MARKER_PALETTE=['#b23b3b','#3f6fa8','#2f6b5e','#c9a227','#b4552d','#7a5ea8'];
const MARKER_SHAPES=['dot','ring','double_ring','bullseye','square','square_ring','diamond','diamond_ring',
  'triangle','triangle_ring','triangle_down','star4','star5','star6','cross','x','asterisk','chevron',
  'bar_h','bar_v','bar_diag','hash','dot_square','dot_triangle','circle_cross'];
const MARKER_LABELS={dot:'圆点',ring:'圆环',double_ring:'双环',bullseye:'靶心',square:'实心方块',
  square_ring:'空心方块',diamond:'实心菱形',diamond_ring:'空心菱形',triangle:'上三角',
  triangle_ring:'空心三角',triangle_down:'下三角',star4:'四角星',star5:'五角星',star6:'六角星',
  cross:'十字',x:'叉号',asterisk:'米字',chevron:'山形',bar_h:'横杠',bar_v:'竖杠',
  bar_diag:'斜杠',hash:'井字',dot_square:'方心点',dot_triangle:'三角心点',circle_cross:'圆内十字'};

const clamp=(v,a,b)=>Math.max(a,Math.min(b,Math.round(v)));
const clampf=(v,a,b)=>Math.max(a,Math.min(b,v));
const inBoard=(x,y,n)=>x>=0&&y>=0&&x<n&&y<n;
const idxOf=(x,y,n)=>y*n+x;
const otherColor=c=>-c;
const colorName=c=>c===1?'黑':c===-1?'白':c===2?'白':'';
const coordLabel=(x,y)=>LETTERS[x]+y;
const esc=s=>String(s==null?'':s).replace(/[&<>"']/g,m=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[m]));
const arrEq=(a,b)=>{if(a.length!==b.length)return false;for(let i=0;i<a.length;i++)if(a[i]!==b[i])return false;return true;};
const uid=prefix=>prefix+'_'+Date.now().toString(36)+'_'+Math.random().toString(36).slice(2,7);
function deepCopy(o){return JSON.parse(JSON.stringify(o));}

/* ================= 几何 ================= */
function buildSquare(n){
  n=clamp(n,3,49);
  const pts=[],edges=[];
  for(let r=0;r<n;r++)for(let c=0;c<n;c++){
    const id=r*n+c;
    pts.push({id,x:c,y:-r,c,r,label:LETTERS[c]+r,ring:Math.min(c,r,n-1-c,n-1-r)});
    if(c>0)edges.push([id-1,id]);
    if(r>0)edges.push([id-n,id]);
  }
  return finishGeom({type:'square',size:n,points:pts,edges,spokes:[],guides:[]});
}
const SQ3=Math.sqrt(3);
function buildTriangle(L){
  L=clamp(L,2,28);
  const U=[[1,0],[0,1],[-1,1],[-1,0],[0,-1],[1,-1]];
  const SECTORS='ABCDEF';
  const pts=[],map={};
  pts.push({id:0,m:0,n:0,x:0,y:0,ring:0,sector:null,index:null,label:'000'});
  map['0,0']=0;
  for(let r=1;r<=L;r++){
    for(let s=0;s<6;s++){
      const a=U[s],b=U[(s+1)%6];
      for(let i=0;i<r;i++){
        const m=r*a[0]+i*(b[0]-a[0]);
        const nn=r*a[1]+i*(b[1]-a[1]);
        const id=pts.length;
        pts.push({id,m,n:nn,x:m+nn*0.5,y:nn*SQ3/2,ring:r,sector:s,index:i,label:r+SECTORS[s]+i});
        map[m+','+nn]=id;
      }
    }
  }
  const edges=[],seen={};
  for(const p of pts)for(const d of U){
    const q=map[(p.m+d[0])+','+(p.n+d[1])];
    if(q===undefined)continue;
    const lo=Math.min(p.id,q),hi=Math.max(p.id,q),k=lo+'_'+hi;
    if(!seen[k]){seen[k]=true;edges.push([lo,hi]);}
  }
  const spokes=[];
  for(let s=0;s<6;s++){
    let prev=0;
    for(let r=1;r<=L;r++){
      const id=map[(r*U[s][0])+','+(r*U[s][1])];
      if(id===undefined)continue;
      spokes.push([prev,id]);prev=id;
    }
  }
  return finishGeom({type:'triangle',size:L,points:pts,edges,spokes,guides:[]});
}
function buildHex(R){
  R=clamp(R,1,19);
  const SECTORS='ABCDEF';
  const cells=[];
  for(let q=-R;q<=R;q++){
    const lo=Math.max(-R,-q-R),hi=Math.min(R,-q+R);
    for(let r=lo;r<=hi;r++){
      const d=Math.max(Math.abs(q),Math.abs(r),Math.abs(q+r));
      cells.push({q,r,d,x:SQ3*(q+r/2),y:1.5*r});
    }
  }
  const CO=[[SQ3/2,0.5],[0,1],[-SQ3/2,0.5],[-SQ3/2,-0.5],[0,-1],[SQ3/2,-0.5]];
  const vmap={},pts=[],inc=[],eset={},edges=[];
  for(const c of cells){
    const ids=[];
    for(let k=0;k<6;k++){
      const x=c.x+CO[k][0],y=c.y+CO[k][1];
      const key=Math.round(x*1e5)+'_'+Math.round(y*1e5);
      let id=vmap[key];
      if(id===undefined){id=pts.length;pts.push({id,x,y,ring:-1});vmap[key]=id;inc.push([]);}
      ids.push(id);inc[id].push(c.d);
    }
    c.ids=ids;
    for(let k=0;k<6;k++){
      const a=ids[k],b=ids[(k+1)%6],lo=Math.min(a,b),hi=Math.max(a,b),key=lo+'_'+hi;
      if(!eset[key]){eset[key]=true;edges.push([lo,hi]);}
    }
  }
  const adj=Array.from({length:pts.length},()=>[]);
  for(const [a,b] of edges){adj[a].push(b);adj[b].push(a);}
  for(let r=0;r<=R;r++){
    for(const p of pts){
      if(p.ring!==-1)continue;
      let cnt=0;for(const d of inc[p.id])if(d<=r)cnt++;
      if(cnt>0&&cnt<3)p.ring=r;
    }
  }
  const ringIds=[];
  for(const p of pts){while(ringIds.length<=p.ring)ringIds.push([]);ringIds[p.ring].push(p.id);}
  for(let r=0;r<=R;r++){
    const ids=ringIds[r];if(!ids.length)continue;
    const inRing=new Set(ids);let start=ids[0];
    for(const id of ids){const p=pts[id],s=pts[start];if(p.x>s.x+1e-9||(Math.abs(p.x-s.x)<1e-9&&p.y>s.y))start=id;}
    const order=[start];let prev=-1,cur=start,guard=0;
    while(order.length<ids.length&&guard<10000){
      const ns=adj[cur].filter(n=>inRing.has(n)&&n!==prev);
      if(!ns.length)break;
      const nxt=ns[0];prev=cur;cur=nxt;order.push(cur);guard++;
    }
    let area=0;
    for(let i=0;i<order.length;i++){const a=pts[order[i]],b=pts[order[(i+1)%order.length]];area+=a.x*b.y-b.x*a.y;}
    if(area<0){const rest=order.slice(1).reverse();order.length=0;order.push(start,...rest);}
    const per=2*r+1;
    order.forEach((id,k)=>{const p=pts[id];p.sector=Math.floor(k/per);p.index=k%per;p.label=r+SECTORS[p.sector]+p.index;});
  }
  const edgeUse={};
  for(const c of cells)for(let k=0;k<6;k++){
    const a=c.ids[k],b=c.ids[(k+1)%6],key=Math.min(a,b)+'_'+Math.max(a,b);
    edgeUse[key]=(edgeUse[key]||0)+1;
  }
  const boundary=[];
  for(const key in edgeUse){if(edgeUse[key]!==1)continue;const [a,b]=key.split('_').map(Number);boundary.push([a,b]);}
  const guides=[];
  for(let s=0;s<6;s++){
    const ang=s*Math.PI/3,dx=Math.cos(ang),dy=Math.sin(ang);let tMin=Infinity;
    for(const [ia,ib] of boundary){
      const A=pts[ia],B=pts[ib],ex=B.x-A.x,ey=B.y-A.y,den=dx*ey-dy*ex;
      if(Math.abs(den)<1e-9)continue;
      const t=(A.x*ey-A.y*ex)/den,u=(A.x*dy-A.y*dx)/den;
      if(u>=-1e-6&&u<=1+1e-6&&t>0&&t<tMin)tMin=t;
    }
    if(tMin<Infinity)guides.push({x0:0,y0:0,x1:dx*tMin,y1:dy*tMin});
  }
  return finishGeom({type:'hex',size:R,points:pts,edges,spokes:[],guides});
}
function finishGeom(raw){
  const adj=Array.from({length:raw.points.length},()=>[]);
  for(const [a,b] of raw.edges){adj[a].push(b);adj[b].push(a);}
  const byLabel={};for(const p of raw.points)byLabel[p.label]=p.id;
  return {...raw,adj,byLabel,n:raw.points.length};
}
function buildBoard(type,size){
  if(type==='triangle')return buildTriangle(size);
  if(type==='hex')return buildHex(size);
  return buildSquare(size);
}

/* ================= 地形模板归一化 ================= */
function normalizeRay(raw){
  const r=deepCopy(raw||{});
  if(!DIRS[r.dir])r.dir='right';
  r.cut=r.cut&&typeof r.cut==='object'?deepCopy(r.cut):{};
  r.cut.type=CUT_TYPES.includes(r.cut.type)?r.cut.type:'none';
  r.cut.ordinal=Math.max(0,parseInt(r.cut.ordinal==null?1:r.cut.ordinal,10));
  r.cut.include=!!r.cut.include;
  r.conditions=(Array.isArray(r.conditions)?r.conditions:[]).filter(c=>c&&CONDITION_TYPES.includes(c.type)&&CMP_TYPES.includes(c.cmp)).map(c=>({type:c.type,cmp:c.cmp,value:clamp(parseInt(c.value||0,10),0,18)}));
  r.conditionCombine=r.conditionCombine==='AND'?'AND':'OR';
  return r;
}
function validHex(s){return /^#[0-9a-fA-F]{6}$/.test(s);}
function normalizeTemplate(t0){
  const t=deepCopy(t0||{});
  t.controlMode=CONTROL_MODES.includes(t.controlMode)?t.controlMode:'none';
  t.center=t.center&&typeof t.center==='object'?t.center:{x:0,y:0};
  t.center.x=clamp(parseInt(t.center.x||0,10),0,MAX_BOARD-1);
  t.center.y=clamp(parseInt(t.center.y||0,10),0,MAX_BOARD-1);
  const builtin=!!t.builtin;t.builtin=builtin;
  const a=t.attrs&&typeof t.attrs==='object'?t.attrs:{};
  t.attrs={permanentForbidden:builtin&&!!a.permanentForbidden,suppliesQi:a.suppliesQi!==false,
    vision:clamp(parseInt(a.vision||0,10),0,4),spread:clamp(parseInt(a.spread||1,10),1,9),
    neighborSurcharge:clamp(parseInt(a.neighborSurcharge||0,10),0,255)};
  const rv=t.reverse&&typeof t.reverse==='object'?t.reverse:{};
  const legacyResult=String(rv.outcome||'allow')==='forbid'?'enemy':'own';
  t.reverse={enabled:t.controlMode==='centerToPoint'||t.controlMode==='centerToRay',
    centerState:REVERSE_STATES.includes(rv.centerState)?rv.centerState:'none'};
  const reversePoints=t.controlMode==='centerToPoint';
  t.points=(Array.isArray(t.points)?t.points:[]).map(p=>{
    const dx=parseInt(p.dx||0,10),dy=parseInt(p.dy||0,10);
    if(reversePoints)return {dx,dy,result:NEED_TYPES.includes(p.result)?p.result:legacyResult};
    return {dx,dy,need:NEED_TYPES.includes(p.need)?p.need:'empty'};
  });
  t.rays=(Array.isArray(t.rays)?t.rays:[]).map(normalizeRay);
  t.pointCombine=t.pointCombine==='AND'?'AND':'OR';
  t.rayGroupCombine=t.rayGroupCombine==='AND'?'AND':'OR';
  t.conditionMode=t.conditionMode==='forbid'?'forbid':'allow';
  let c=String(t.color||MARKER_PALETTE[0]).trim();
  if(c.length===6)c='#'+c;
  t.color=validHex(c)?c.toLowerCase():MARKER_PALETTE[0];
  let c2=String(t.color2||t.color).trim();
  if(c2.length===6)c2='#'+c2;
  t.color2=validHex(c2)?c2.toLowerCase():t.color;
  const m=String(t.marker||'dot');
  t.marker=(MARKER_SHAPES.includes(m)||(builtin&&m==='mountain'))?m:'dot';
  if(!t.id)t.id=uid('tpl');
  return t;
}
function validateTemplate(t0){
  const t=normalizeTemplate(t0),errors=[];
  if(!String(t.name||'').trim())errors.push('模板需要一个名称。');
  if(t.controlMode==='pointToCenter'){
    if(t.rays.length)errors.push('点集 → 中心模式不能夹带射线；点集与射线互斥。');
    if(!t.points.length)errors.push('点集 → 中心模式至少需要 1 个邻域点。');
  }else if(t.controlMode==='rayToCenter'){
    if(t.points.length)errors.push('射线 → 中心模式不能夹带点集；点集与射线互斥。');
    if(!t.rays.length)errors.push('射线 → 中心模式至少需要 1 条射线。');
  }else if(t.controlMode==='centerToPoint'){
    if(t.rays.length)errors.push('中心 → 点集模式不能夹带射线；点集与射线互斥。');
    if(!t.points.length)errors.push('中心 → 点集模式至少需要 1 个受控邻域点。');
  }else if(t.controlMode==='centerToRay'){
    if(t.points.length)errors.push('中心 → 射线模式不能夹带点集；点集与射线互斥。');
    if(!t.rays.length)errors.push('中心 → 射线模式至少需要 1 条射线。');
  }else if(t.points.length||t.rays.length)errors.push('无控制模式不能加点集或射线；要加条件请先切换玩法模式。');
  for(const p of t.points){
    if(!inBoard(t.center.x+p.dx,t.center.y+p.dy,MAX_BOARD))
      errors.push('邻域点 ('+p.dx+', '+p.dy+') 超出 '+MAX_BOARD+'×'+MAX_BOARD+' 模板范围。');
  }
  const seenDirs=[];
  t.rays.forEach((ray,i)=>{
    const label='第 '+(i+1)+' 条射线';
    if(!DIRS[ray.dir])errors.push(label+' 的方向无效：'+ray.dir+'。');
    else if(t.controlMode==='centerToRay'&&seenDirs.includes(ray.dir))errors.push(label+' 与前面的射线方向重复：'+ray.dir+'。');
    seenDirs.push(ray.dir);
    if(t.controlMode==='rayToCenter'||t.controlMode==='centerToRay'){
      if(!ray.conditions.length)errors.push(label+' 至少需要 1 条计数判据。');
      if(ray.conditions.length>3)errors.push(label+' 最多 3 条计数判据。');
      const seen=[];
      for(const c of ray.conditions){if(seen.includes(c.type))errors.push(label+' 的判据类型重复：'+c.type);seen.push(c.type);}
      if(ray.cut.type!=='none'&&ray.cut.ordinal<1)errors.push(label+' 的截取序号必须 ≥ 1。');
      if(ray.cut.type!=='none'&&ray.cut.ordinal>18)errors.push(label+' 的截取序号必须 ≤ 18。');
    }
  });
  return {ok:errors.length===0,errors,template:t};
}
function stateMatches(state,boardVal,mover){
  switch(state){
    case 'none':case 'empty':return boardVal===0;
    case 'own':return boardVal===mover;
    case 'enemy':return boardVal===otherColor(mover);
    case 'any':return boardVal!==0;
  }
  return false;
}
function pointResultAllows(result,matches){
  if(result==='empty')return false;
  if(result==='any')return true;
  if(result==='own')return matches;
  if(result==='enemy')return !matches;
  return true;
}
function pointResultReason(result,matches){
  if(result==='empty')return '该点结果「无子」，禁落';
  if(result==='own')return '中心状态不匹配，该点结果翻为「异方子」，只许另一方落子';
  if(result==='enemy')return '中心状态匹配，该点结果「异方子」，只许另一方落子';
  return '该点禁落';
}
function pointResultAt(t,dx,dy){
  for(const p of t.points)if(p.dx===dx&&p.dy===dy)return NEED_TYPES.includes(p.result)?p.result:'own';
  return 'empty';
}
function compareVal(cmp,actual,expected){return cmp==='>='?actual>=expected:cmp==='<='?actual<=expected:actual===expected;}

/* ================= 地形引擎 ================= */
class TerrainEngine{
  constructor(templates,instances,n){
    this.templates={};this.n=n;
    for(const t of templates)this.templates[t.id]=t;
    this.setInstances(instances||[]);
  }
  setInstances(instances){
    this.instances=deepCopy(instances||[]);this.centerMap={};this.scopeMap={};this.rayInstances=[];
    for(const inst of this.instances){
      const t=this.getTemplate(inst.templateId);
      if(!t)continue;
      const cx=inst.cx|0,cy=inst.cy|0;
      if(!inBoard(cx,cy,this.n))continue;
      const ck=cx+','+cy;(this.centerMap[ck]=this.centerMap[ck]||[]).push(inst);
      if(t.controlMode==='centerToRay'){this.rayInstances.push(inst);continue;}
      for(const p of t.points){
        const sx=cx+p.dx,sy=cy+p.dy;
        if(!inBoard(sx,sy,this.n))continue;
        const sk=sx+','+sy;(this.scopeMap[sk]=this.scopeMap[sk]||[]).push(inst);
      }
    }
  }
  getTemplate(id){return this.templates[id]||null;}
  getCenterInstances(x,y){return this.centerMap[x+','+y]||[];}
  getScopeInstances(x,y){return this.scopeMap[x+','+y]||[];}
  isPermanentForbidden(x,y){
    for(const inst of this.getCenterInstances(x,y)){const t=this.getTemplate(inst.templateId);if(t&&t.attrs.permanentForbidden)return true;}
    return false;
  }
  isNoQi(x,y){
    for(const inst of this.getCenterInstances(x,y)){const t=this.getTemplate(inst.templateId);if(t&&!t.attrs.suppliesQi)return true;}
    return false;
  }
  getMergedAttrs(x,y){
    const m={permanentForbidden:false,suppliesQi:true,vision:0,spread:1,neighborSurcharge:0};
    for(const inst of this.getCenterInstances(x,y)){
      const t=this.getTemplate(inst.templateId);if(!t)continue;const a=t.attrs;
      m.permanentForbidden=m.permanentForbidden||a.permanentForbidden;
      m.suppliesQi=m.suppliesQi&&a.suppliesQi;
      m.vision=Math.max(m.vision,a.vision);m.spread=Math.max(m.spread,a.spread);
      m.neighborSurcharge=Math.max(m.neighborSurcharge,a.neighborSurcharge);
    }
    return m;
  }
  evaluatePointSet(t,cx,cy,mover,board){
    const results=[];let all=true;
    for(const p of t.points){
      const nx=cx+p.dx,ny=cy+p.dy;let state='out',matched=false;
      if(inBoard(nx,ny,this.n)){
        const bv=board[idxOf(nx,ny,this.n)];
        state=bv===0?'empty':(bv===mover?'own':'enemy');
        matched=stateMatches(p.need,bv,mover);
      }else if(p.need==='empty')matched=true;
      results.push({dx:p.dx,dy:p.dy,x:nx,y:ny,need:p.need,state,match:matched});
      if(!matched)all=false;
    }
    const passed=t.pointCombine==='AND'?all:results.some(r=>r.match);
    return {results,pass:passed,combine:t.pointCombine};
  }
  evaluateRay(ray,cx,cy,mover,board){
    const d=DIRS[ray.dir];const cells=[],counts={empty:0,own:0,enemy:0};let x=cx,y=cy,stopType='edge',step=0;
    while(true){
      x+=d[0];y+=d[1];
      if(!inBoard(x,y,this.n))break;
      if(this.isPermanentForbidden(x,y)){stopType='forbidden';break;}
      step++;
      const bv=board[idxOf(x,y,this.n)];
      const state=bv===0?'empty':(bv===mover?'own':'enemy');
      cells.push({x,y,index:step,state,board:bv});
      counts[state]++;
    }
    const cut=ray.cut||{type:'none'};let cutFound=false,cutMissing=false,cutIndex=-1,cutX=-1,cutY=-1;
    if(cut.type!=='none'){
      let seen=0;
      for(const c of cells){
        const hit=cut.type==='empty'?c.state==='empty':cut.type==='own'?c.state==='own':cut.type==='enemy'?c.state==='enemy':c.state!=='empty';
        if(hit){seen++;if(seen===(cut.ordinal||1)){cutFound=true;cutIndex=c.index;cutX=c.x;cutY=c.y;break;}}
      }
      if(!cutFound)cutMissing=true;
    }
    let segment=[];
    if(cutMissing)segment=[];
    else if(cutFound)segment=cells.filter(c=>c.index<cutIndex||(c.index===cutIndex&&cut.include));
    else segment=cells.slice();
    const segCounts={empty:0,own:0,enemy:0};for(const c of segment)segCounts[c.state]++;
    const condResults=(ray.conditions||[]).map(cond=>{
      const actual=segCounts[cond.type];const ok=compareVal(cond.cmp,actual,cond.value);
      return {type:cond.type,cmp:cond.cmp,value:cond.value,actual,pass:ok};
    });
    let condPass=false;
    if(!condResults.length)condPass=true;
    else if(ray.conditionCombine==='AND')condPass=condResults.every(c=>c.pass);
    else condPass=condResults.some(c=>c.pass);
    const passed=!cutMissing&&condPass;
    return {dir:ray.dir,cells,segment,counts:segCounts,cutFound,cutMissing,cutIndex,cutX,cutY,
      conditions:condResults,conditionCombine:ray.conditionCombine,pass:passed,stopType,
      failReason:cutMissing?'cutMissing':!condPass?'condition':''};
  }
  evaluateRaySet(t,cx,cy,mover,board){
    const rays=t.rays.map(r=>this.evaluateRay(r,cx,cy,mover,board));
    let passed=false;
    if(!rays.length)passed=true;
    else if(t.rayGroupCombine==='AND')passed=rays.every(r=>r.pass);
    else passed=rays.some(r=>r.pass);
    return {rays,pass:passed,combine:t.rayGroupCombine};
  }
  evaluateForward(t,cx,cy,mover,board){
    const cond=t.conditionMode||'allow';
    if(t.controlMode==='pointToCenter'){const ps=this.evaluatePointSet(t,cx,cy,mover,board);return {kind:'point',detail:ps,allowed:cond==='allow'?ps.pass:!ps.pass,conditionMode:cond};}
    if(t.controlMode==='rayToCenter'){const rs=this.evaluateRaySet(t,cx,cy,mover,board);return {kind:'ray',detail:rs,allowed:cond==='allow'?rs.pass:!rs.pass,conditionMode:cond};}
    return {kind:'none',detail:{},allowed:true,conditionMode:cond};
  }
  evaluateAdmission(x,y,mover,board){
    let hard=false,forbidden=false;const reasons=[],centerRefs=[],scopeRefs=[];
    for(const inst of this.getCenterInstances(x,y)){
      const t=this.getTemplate(inst.templateId);if(!t)continue;
      centerRefs.push({instanceUid:inst.uid,templateId:t.id,templateName:t.name});
      if(t.attrs.permanentForbidden){hard=true;forbidden=true;reasons.push({templateId:t.id,templateName:t.name,kind:'hard',message:'永禁着'});}
      const adm=this.evaluateForward(t,x,y,mover,board);
      if(!adm.allowed){
        forbidden=true;let msg='准入条件不满足';
        if(adm.conditionMode==='forbid'&&adm.kind!=='none')msg='条件匹配，按「匹配则禁落」禁止';
        reasons.push({templateId:t.id,templateName:t.name,kind:'forward',message:msg,detail:adm.detail});
      }
    }
    for(const inst of this.getScopeInstances(x,y)){
      const t=this.getTemplate(inst.templateId);if(!t)continue;
      scopeRefs.push({instanceUid:inst.uid,templateId:t.id,templateName:t.name});
      if(!t.reverse.enabled)continue;
      const cx=inst.cx,cy=inst.cy,centerVal=board[idxOf(cx,cy,this.n)];
      const matches=stateMatches(t.reverse.centerState,centerVal,mover);
      const result=pointResultAt(t,x-cx,y-cy);
      if(pointResultAllows(result,matches))continue;
      forbidden=true;
      reasons.push({templateId:t.id,templateName:t.name,kind:'reverse',
        message:'中心 → 点集：'+pointResultReason(result,matches),matches,result});
    }
    for(const inst of this.rayInstances){
      const t=this.getTemplate(inst.templateId);if(!t||!t.reverse.enabled)continue;
      const cx=inst.cx,cy=inst.cy;if(!inBoard(cx,cy,this.n))continue;
      const centerVal=board[idxOf(cx,cy,this.n)];
      const matches=stateMatches(t.reverse.centerState,centerVal,mover);
      if(!matches)continue;
      let hitRay=-1;
      for(let ri=0;ri<t.rays.length;ri++){
        const res=this.evaluateRay(t.rays[ri],cx,cy,mover,board);
        if(!res.pass)continue;
        if(res.segment.some(c=>c.x===x&&c.y===y)){hitRay=ri;break;}
      }
      if(hitRay<0)continue;
      forbidden=true;scopeRefs.push({instanceUid:inst.uid,templateId:t.id,templateName:t.name});
      reasons.push({templateId:t.id,templateName:t.name,kind:'reverse',
        message:'中心 → 射线：中心状态匹配，受控段禁落（第 '+(hitRay+1)+' 条射线）',matches});
    }
    return {allowed:!hard&&!forbidden,hard,forbidden,reasons,centerRefs,scopeRefs};
  }
  getState(x,y){
    const refs=[];
    for(const inst of this.getCenterInstances(x,y)){const t=this.getTemplate(inst.templateId);if(t)refs.push({instanceUid:inst.uid,templateId:t.id,templateName:t.name,attrs:deepCopy(t.attrs)});}
    return {centerRefs:refs,attrs:this.getMergedAttrs(x,y)};
  }
  getPointInfo(x,y){
    const info=this.getState(x,y);info.scopeRefs=[];
    for(const inst of this.getScopeInstances(x,y)){const t=this.getTemplate(inst.templateId);if(t)info.scopeRefs.push({instanceUid:inst.uid,templateId:t.id,templateName:t.name});}
    return info;
  }
}

/* ================= 地形对局 ================= */
class TerrainGame{
  constructor(terrain,n,rules='go'){
    this.terrain=terrain;this.n=n;this.ruleset=rules==='gomoku'?'gomoku':'go';this.reset();
  }
  isGomoku(){return this.ruleset==='gomoku';}
  reset(){
    this.board=new Array(this.n*this.n).fill(0);
    this.turn=1;this.caps={1:0,'-1':0};this.passes=0;this.ended=false;this.moveNo=0;
    this.log=[];this.undoStack=[];this.lastMove=null;this.startedAt=new Date().toISOString();this.endedAt='';
    this.result=this.isGomoku()?'对局进行中（胜负人工）':'对局进行中';
    this.stats={illegal:{terrain:0,occupied:0,ko:0,suicide:0,out:0},captures:0,suicides:0,koBlocked:0,illegalMoves:0};
    this.baseline=this.board.slice();this.baselineHash=this.board.join(',');
  }
  snapshot(){return {board:this.board.slice(),turn:this.turn,caps:{...this.caps},passes:this.passes,
    baseline:this.baseline.slice(),baselineHash:this.baselineHash,moveNo:this.moveNo,
    log:deepCopy(this.log),lastMove:this.lastMove?{...this.lastMove}:null,stats:deepCopy(this.stats),
    ended:this.ended,result:this.result};}
  restore(s){
    this.board=s.board.slice();this.turn=s.turn;this.caps={...s.caps};this.passes=s.passes;
    this.baseline=s.baseline.slice();this.baselineHash=s.baselineHash;this.moveNo=s.moveNo;
    this.log=deepCopy(s.log);this.lastMove=s.lastMove?{...s.lastMove}:null;this.stats=deepCopy(s.stats);
    this.ended=s.ended;this.result=s.result||'对局进行中';
  }
  neighbors(x,y){const out=[];for(const d of [[1,0],[-1,0],[0,1],[0,-1]]){const nx=x+d[0],ny=y+d[1];if(inBoard(nx,ny,this.n))out.push([nx,ny]);}return out;}
  groupOn(x,y,arr,terr){
    const color=this.board[idxOf(x,y,this.n)];if(color===0)return {stones:[],liberties:[]};
    const visited={},liberties={},stack=[[x,y]];visited[idxOf(x,y,this.n)]=true;
    while(stack.length){
      const [cx,cy]=stack.pop();arr.push([cx,cy]);
      for(const [nx,ny] of this.neighbors(cx,cy)){
        const bv=this.board[idxOf(nx,ny,this.n)];
        if(bv===color){const ni=idxOf(nx,ny,this.n);if(!visited[ni]){visited[ni]=true;stack.push([nx,ny]);}}
        else if(bv===0){if(terr&&terr.isNoQi(nx,ny))continue;liberties[idxOf(nx,ny,this.n)]=true;}
      }
    }
    return {stones:arr,liberties:Object.keys(liberties).map(Number)};
  }
  getGroup(x,y){return this.groupOn(x,y,[],this.terrain);}
  removeDead(color){
    const removed=[],visited={};
    for(let y=0;y<this.n;y++)for(let x=0;x<this.n;x++){
      const i=idxOf(x,y,this.n);if(visited[i]||this.board[i]!==color)continue;
      const g=this.getGroup(x,y);for(const s of g.stones)visited[idxOf(s[0],s[1],this.n)]=true;
      if(!g.liberties.length)for(const s of g.stones){this.board[idxOf(s[0],s[1],this.n)]=0;removed.push(s);}
    }
    return removed;
  }
  probe(x,y){
    if(this.ended)return {ok:false,stage:'ended'};
    if(!inBoard(x,y,this.n))return {ok:false,stage:'out'};
    const i=idxOf(x,y,this.n);
    if(this.board[i]!==0)return {ok:false,stage:'occupied'};
    const adm=this.terrain.evaluateAdmission(x,y,this.turn,this.board);
    if(!adm.allowed)return {ok:false,stage:'terrain',admission:adm};
    if(this.isGomoku())return {ok:true,captured:0,admission:adm};
    const saved=this.board.slice();this.board[i]=this.turn;
    const captured=this.removeDead(otherColor(this.turn));
    const own=this.getGroup(x,y);let stage='';
    if(!own.liberties.length)stage='suicide';else if(arrEq(this.board,this.baseline))stage='ko';
    this.board=saved;
    if(stage==='')return {ok:true,captured:captured.length,admission:adm};
    return {ok:false,stage,admission:adm};
  }
  play(x,y){
    if(this.ended)return {ok:false,stage:'ended',msg:'对局已结束'};
    if(!inBoard(x,y,this.n)){this.stats.illegal.out++;this.stats.illegalMoves++;return {ok:false,stage:'out',msg:'盘外'};}
    const i=idxOf(x,y,this.n);
    if(this.board[i]!==0){this.stats.illegal.occupied++;this.stats.illegalMoves++;return {ok:false,stage:'occupied',msg:'已有棋子',admission:null};}
    const adm=this.terrain.evaluateAdmission(x,y,this.turn,this.board);
    if(!adm.allowed){this.stats.illegal.terrain++;this.stats.illegalMoves++;return {ok:false,stage:'terrain',msg:'地形准入不通过',admission:adm};}
    const snap=this.snapshot();this.undoStack.push(snap);
    this.board[i]=this.turn;let captured=[];
    if(!this.isGomoku()){
      captured=this.removeDead(otherColor(this.turn));
      const own=this.getGroup(x,y);
      if(!own.liberties.length){this.restore(snap);this.undoStack.pop();this.stats.suicides++;this.stats.illegal.suicide++;this.stats.illegalMoves++;return {ok:false,stage:'suicide',msg:'禁自杀：落子后己方无气',admission:adm};}
      if(arrEq(this.board,this.baseline)){this.restore(snap);this.undoStack.pop();this.stats.koBlocked++;this.stats.illegal.ko++;this.stats.illegalMoves++;return {ok:false,stage:'ko',msg:'回提被禁止（劫）',admission:adm};}
      this.caps[this.turn]+=captured.length;this.stats.captures+=captured.length;
      this.baseline=snap.board.slice();this.baselineHash=snap.board.join(',');
    }
    this.passes=0;this.moveNo++;
    const rec={no:this.moveNo,color:this.turn,x,y,label:coordLabel(x,y),captured:captured.length,type:'stone'};
    this.lastMove={x,y,color:this.turn,captured:captured.length};
    this.log.push(rec);this.turn=otherColor(this.turn);
    return {ok:true,captured:captured.length,board:this.board.slice(),move:rec,admission:adm};
  }
  doPass(){
    if(this.ended)return {ok:false,msg:'对局已结束'};
    this.undoStack.push(this.snapshot());this.passes++;
    this.log.push({no:this.moveNo+1,color:this.turn,type:'pass',captured:0});
    this.turn=otherColor(this.turn);
    if(this.passes>=2&&!this.isGomoku()){this.ended=true;this.endedAt=new Date().toISOString();this.result='双虚着终局，未计分';}
    return {ok:true,passes:this.passes,board:this.board.slice()};
  }
  undo(){if(!this.undoStack.length)return {ok:false,msg:'没有可悔的棋'};this.restore(this.undoStack.pop());return {ok:true};}
  ownsLastMove(color){return this.log.length>0&&this.log[this.log.length-1].color===color;}
  lastMoveType(){return this.log.length?this.log[this.log.length-1].type:'';}
  moveSerial(){return this.log.length;}
  undoFor(color){if(!this.ownsLastMove(color))return {ok:false,stage:'not_yours',msg:'只能悔自己刚下的一手'};return this.undo();}
  getQiMap(){
    const map={};
    for(let y=0;y<this.n;y++)for(let x=0;x<this.n;x++){
      const i=idxOf(x,y,this.n);if(this.board[i]===0||Object.prototype.hasOwnProperty.call(map,i))continue;
      const g=this.getGroup(x,y);for(const s of g.stones)map[idxOf(s[0],s[1],this.n)]=g.liberties.length;
    }
    return map;
  }
  findKoPoints(){
    if(this.isGomoku()||!this.baseline.length)return [];
    if(this.baseline.length!==this.board.length)return this.findKoFull();
    let added=0,removed=0,cand=-1;
    for(let i=0;i<this.board.length;i++){
      const b=this.baseline[i],c=this.board[i];if(b===c)continue;
      if(b===0)added++;else if(c===0){removed++;cand=i;}else return this.findKoFull();
    }
    if(added===0)return removed===0?[]:this.findKoFull();
    if(added!==1)return this.findKoFull();
    if(removed===0)return [];
    if(removed>1)return [];
    const x=cand%this.n,y=Math.floor(cand/this.n);
    if(this.terrain.isPermanentForbidden(x,y))return [];
    if(!this.terrain.evaluateAdmission(x,y,this.turn,this.board).allowed)return [];
    const snap=this.snapshot();this.board[cand]=this.turn;
    this.removeDead(otherColor(this.turn));
    const own=this.getGroup(x,y);
    const isKo=own.liberties.length>0&&arrEq(this.board,this.baseline);
    this.restore(snap);
    return isKo?[{x,y,label:coordLabel(x,y)}]:[];
  }
  findKoFull(){
    const out=[];
    for(let y=0;y<this.n;y++)for(let x=0;x<this.n;x++){
      const i=idxOf(x,y,this.n);if(this.board[i]!==0)continue;
      if(this.terrain.isPermanentForbidden(x,y))continue;
      if(!this.terrain.evaluateAdmission(x,y,this.turn,this.board).allowed)continue;
      const snap=this.snapshot();this.board[i]=this.turn;this.removeDead(otherColor(this.turn));
      const own=this.getGroup(x,y);
      const isKo=own.liberties.length>0&&arrEq(this.board,this.baseline);
      this.restore(snap);
      if(isKo)out.push({x,y,label:coordLabel(x,y)});
    }
    return out;
  }
  serialize(){
    return {size:this.n,ruleset:this.ruleset,board:this.board.slice(),turn:this.turn,
      caps:{black:this.caps[1],white:this.caps[-1]},passes:this.passes,ended:this.ended,
      baseline:this.baseline.slice(),baselineHash:this.baselineHash,moveNo:this.moveNo,
      log:deepCopy(this.log),lastMove:this.lastMove?{...this.lastMove}:null,
      stats:deepCopy(this.stats),result:this.result};
  }
}

/* ================= 纯盘对局（三角 / 六边） ================= */
class BoardGame{
  constructor(geom,rules='go'){
    this.adj=geom.adj;this.geom=geom;this.ruleset=rules==='gomoku'?'gomoku':'go';
    this.board=new Array(geom.points.length).fill(0);
    this.turn=1;this.caps={1:0,2:0};this.passes=0;this.ended=false;this.koBaseline=this.board.slice();
    this.koHash=this.board.join(',');this.moveNo=0;this.log=[];this.undoStack=[];this.lastMove=null;
    this.startedAt=new Date().toISOString();this.endedAt='';
    this.stats={illegal:{terrain:0,occupied:0,ko:0,suicide:0,out:0},captures:0,suicides:0,koBlocked:0,illegalMoves:0};
  }
  isGomoku(){return this.ruleset==='gomoku';}
  static other(c){return 3-c;}
  groupAt(id,arr){
    const color=this.board[id];arr=arr||[];
    if(color===0)return {stones:[],liberties:[]};
    const visited={},liberties={},stack=[id];visited[id]=true;
    while(stack.length){const v=stack.pop();arr.push(v);
      for(const n of this.adj[v]){
        if(this.board[n]===color){if(!visited[n]){visited[n]=true;stack.push(n);}}
        else if(this.board[n]===0)liberties[n]=true;
      }
    }
    return {stones:arr,liberties:Object.keys(liberties).map(Number)};
  }
  analyze(id){
    if(this.board[id]===0)return {};
    const g=this.groupAt(id);let minLib=Infinity,maxLib=-Infinity;
    for(const s of g.stones){const gg=this.groupAt(s);minLib=Math.min(minLib,gg.liberties.length);maxLib=Math.max(maxLib,gg.liberties.length);}
    return {color:this.board[id],size:g.stones.length,liberties:g.liberties.length,min_lib:minLib,max_lib:maxLib};
  }
  snapshot(){return {board:this.board.slice(),turn:this.turn,caps:{...this.caps},passes:this.passes,
    koBaseline:this.koBaseline.slice(),koHash:this.koHash,moveNo:this.moveNo,log:deepCopy(this.log),
    lastMove:this.lastMove?{...this.lastMove}:null,stats:deepCopy(this.stats)};}
  restore(s){
    this.board=s.board.slice();this.turn=s.turn;this.caps={...s.caps};this.passes=s.passes;
    this.koBaseline=s.koBaseline.slice();this.koHash=s.koHash;this.moveNo=s.moveNo;
    this.log=deepCopy(s.log);this.lastMove=s.lastMove?{...s.lastMove}:null;this.stats=deepCopy(s.stats);this.ended=false;
  }
  noteIllegal(stage,msg,boardState){if(this.stats.illegal[stage]!==undefined)this.stats.illegal[stage]++;this.stats.illegalMoves++;return {ok:false,stage,msg,board:boardState};}
  playAt(id){
    if(this.ended)return this.noteIllegal('ended','对局已结束');
    if(id<0||id>=this.board.length){this.stats.illegal.out++;this.stats.illegalMoves++;return {ok:false,stage:'out',msg:'盘外'};}
    if(this.board[id]!==0)return this.noteIllegal('occupied','已有棋子',this.board);
    const snap=this.snapshot();this.undoStack.push(snap);this.board[id]=this.turn;let captured=[];
    if(!this.isGomoku()){
      for(const n of this.adj[id])if(this.board[n]===BoardGame.other(this.turn)){
        const g=this.groupAt(n);if(!g.liberties.length)for(const s of g.stones)if(!captured.includes(s))captured.push(s);
      }
      for(const s of captured)this.board[s]=0;
      const own=this.groupAt(id);
      if(!own.liberties.length){this.restore(snap);this.undoStack.pop();this.stats.suicides++;return this.noteIllegal('suicide','禁自杀：落子后己方无气',this.board);}
      if(arrEq(this.board,this.koBaseline)){this.restore(snap);this.undoStack.pop();this.stats.koBlocked++;return this.noteIllegal('ko','回提被禁止（劫）',this.board);}
      this.caps[this.turn]+=captured.length;this.stats.captures+=captured.length;
      this.koBaseline=snap.board.slice();this.koHash=snap.board.join(',');
    }
    this.passes=0;this.moveNo++;
    const rec={no:this.moveNo,color:this.turn,x:id,label:null,captured:captured.length,type:'stone'};
    this.lastMove={x:id,color:this.turn,captured:captured.length};this.log.push(rec);this.turn=BoardGame.other(this.turn);
    return {ok:true,captured:captured.length,board:this.board.slice(),move:rec};
  }
  probe(id){
    if(this.ended)return {ok:false,stage:'ended'};
    if(id<0||id>=this.board.length)return {ok:false,stage:'out'};
    if(this.board[id]!==0)return {ok:false,stage:'occupied'};
    if(this.isGomoku())return {ok:true,captured:0};
    const saved=this.board.slice();this.board[id]=this.turn;const captured=[];
    for(const n of this.adj[id])if(this.board[n]===BoardGame.other(this.turn)){
      const g=this.groupAt(n);if(!g.liberties.length)for(const s of g.stones)if(!captured.includes(s))captured.push(s);
    }
    for(const s of captured)this.board[s]=0;
    const own=this.groupAt(id);let stage='';
    if(!own.liberties.length)stage='suicide';else if(arrEq(this.board,this.koBaseline))stage='ko';
    this.board=saved;
    if(!stage)return {ok:true,captured:captured.length};
    return {ok:false,stage};
  }
  doPass(){
    if(this.ended)return {ok:false,msg:'对局已结束'};
    this.undoStack.push(this.snapshot());this.passes++;
    this.log.push({no:this.moveNo+1,color:this.turn,type:'pass',captured:0});
    this.turn=BoardGame.other(this.turn);
    if(this.passes>=2&&!this.isGomoku()){this.ended=true;this.endedAt=new Date().toISOString();}
    return {ok:true,passes:this.passes,board:this.board.slice()};
  }
  undo(){if(!this.undoStack.length)return {ok:false,msg:'没有可悔的棋'};this.restore(this.undoStack.pop());return {ok:true};}
  ownsLastMove(color){return this.log.length>0&&this.log[this.log.length-1].color===color;}
  lastMoveType(){return this.log.length?this.log[this.log.length-1].type:'';}
  moveSerial(){return this.log.length;}
  undoFor(color){if(!this.ownsLastMove(color))return {ok:false,stage:'not_yours',msg:'只能悔自己刚下的一手'};return this.undo();}
  summary(){
    let b=0,w=0;for(const v of this.board){if(v===1)b++;else if(v===2)w++;}
    let resultText='对局进行中';
    if(this.isGomoku())resultText='对局进行中（胜负人工）';else if(this.ended)resultText='双虚着终局，未计分';
    return {turn:this.turn,moves:this.moveNo,black:b,white:w,caps:{...this.caps},passes:this.passes,ended:this.ended,result:resultText};
  }
  findKoPoints(){
    if(this.isGomoku()||!this.koBaseline.length)return [];
    if(this.koBaseline.length!==this.board.length)return this.findKoFull();
    let added=0,removed=0,cand=-1;
    for(let i=0;i<this.board.length;i++){
      const b=this.koBaseline[i],c=this.board[i];if(b===c)continue;
      if(b===0)added++;else if(c===0){removed++;cand=i;}else return this.findKoFull();
    }
    if(added===0)return removed===0?[]:this.findKoFull();
    if(added!==1)return this.findKoFull();
    if(removed===0)return [];
    if(removed>1)return [];
    const saved=this.board.slice();this.board[cand]=this.turn;const captured=[];
    for(const nb of this.adj[cand])if(this.board[nb]===BoardGame.other(this.turn)){
      const g=this.groupAt(nb);if(!g.liberties.length)for(const s of g.stones)if(!captured.includes(s))captured.push(s);
    }
    for(const s of captured)this.board[s]=0;
    const own=this.groupAt(cand);const isKo=own.liberties.length>0&&arrEq(this.board,this.koBaseline);
    this.board=saved;return isKo?[{index:cand}]:[];
  }
  findKoFull(){
    const out=[];
    for(let i=0;i<this.board.length;i++){
      if(this.board[i]!==0)continue;
      const saved=this.board.slice();this.board[i]=this.turn;const captured=[];
      for(const n of this.adj[i])if(this.board[n]===BoardGame.other(this.turn)){
        const g=this.groupAt(n);if(!g.liberties.length)for(const s of g.stones)if(!captured.includes(s))captured.push(s);
      }
      for(const s of captured)this.board[s]=0;
      const own=this.groupAt(i);const isKo=own.liberties.length>0&&arrEq(this.board,this.koBaseline);
      this.board=saved;if(isKo)out.push({index:i});
    }
    return out;
  }
  serialize(){
    return {board:this.board.slice(),turn:this.turn,caps:{...this.caps},passes:this.passes,
      koBaseline:this.koBaseline.slice(),koHash:this.koHash,moveNo:this.moveNo,log:deepCopy(this.log),
      lastMove:this.lastMove?{...this.lastMove}:null,stats:deepCopy(this.stats),ended:this.ended,endedAt:this.endedAt};
  }
  applySerialized(s){
    if(!s)return;
    this.board=s.board.slice();this.turn=s.turn;this.caps={...s.caps};this.passes=s.passes;
    this.koBaseline=(s.koBaseline||this.board).slice();this.koHash=s.koHash||this.koBaseline.join(',');
    this.moveNo=s.moveNo;this.log=deepCopy(s.log||[]);this.lastMove=s.lastMove?{...s.lastMove}:null;
    this.stats=deepCopy(s.stats||this.stats);this.ended=!!s.ended;this.endedAt=s.endedAt||'';this.undoStack=[];
  }
}

/* ================= 内置模板 / 示例布局 ================= */
function seedTemplates(){
  const now=Math.floor(Date.now()/1000);
  const ray=(dir,cut,conditions,combine='OR')=>({dir,cut:deepCopy(cut),conditions:deepCopy(conditions),conditionCombine:combine});
  const base=(id,name,note,color,marker,mode,points,rays)=>({id,name,note,controlMode:mode,center:{x:9,y:9},
    attrs:{permanentForbidden:false,suppliesQi:true,vision:0,spread:1,neighborSurcharge:0},
    color,marker,points:deepCopy(points),rays:deepCopy(rays),pointCombine:'OR',rayGroupCombine:'OR',
    conditionMode:'allow',reverse:{enabled:false,centerState:'none'},builtin:false,createdAt:now,updatedAt:now});
  const mountain={id:'tpl_mountain',name:'山',
    note:'内置模板：中心永禁着、不供气。相当于盘边，沿边摆一排就是一道墙；不可编辑或删除。',
    controlMode:'none',center:{x:9,y:9},
    attrs:{permanentForbidden:true,suppliesQi:false,vision:0,spread:1,neighborSurcharge:255},
    color:'#2f6f8f',color2:'#4f8f6a',marker:'mountain',points:[],rays:[],
    pointCombine:'OR',rayGroupCombine:'OR',conditionMode:'allow',
    reverse:{enabled:false,centerState:'none'},builtin:true,createdAt:now,updatedAt:now};
  const fourRays=['right','down','left','up'].map(d=>ray(d,{type:'own',ordinal:1,include:false},[{type:'enemy',cmp:'=',value:0}]));
  const cannonRays=['right','down','left','up'].map(d=>ray(d,{type:'own',ordinal:1,include:false},[{type:'enemy',cmp:'>=',value:1}]));
  const raylock={
    id:'tpl_raylock',name:'射线锁',
    note:'中心有敌方子时，上下左右四条射线在找到第 2 个空点后，锁住它之前的这一段；找不到截断点则该射线失效，截断点移动后按新位置重算。可编辑删除。',
    controlMode:'centerToRay',center:{x:9,y:9},
    attrs:{permanentForbidden:false,suppliesQi:true,vision:0,spread:1,neighborSurcharge:0},
    color:'#7a5ea8',marker:'cross',points:[],rays:['up','right','down','left'].map(d=>ray(d,{type:'empty',ordinal:2,include:false},[{type:'empty',cmp:'>=',value:1}])),
    pointCombine:'OR',rayGroupCombine:'OR',conditionMode:'allow',
    reverse:{enabled:true,centerState:'enemy'},builtin:false,createdAt:now,updatedAt:now};
  return [mountain,
    base('tpl_shuai','帅','象棋「帅」的走法：中心上下左右任一格有己方子，才可落子。四个正向邻点取 OR（点集 → 中心）。','#dfa417','cross','pointToCenter',[{dx:1,dy:0,need:'own'},{dx:0,dy:1,need:'own'},{dx:-1,dy:0,need:'own'},{dx:0,dy:-1,need:'own'}],[]),
    base('tpl_shi','仕','象棋「仕」的走法：中心四个斜角任一格有己方子，才可落子。四个斜向邻点取 OR（点集 → 中心）。','#276dad','x','pointToCenter',[{dx:1,dy:1,need:'own'},{dx:-1,dy:1,need:'own'},{dx:-1,dy:-1,need:'own'},{dx:1,dy:-1,need:'own'}],[]),
    base('tpl_xiang','相','象棋「相」的走法：中心四个田字斜角（±2, ±2）任一格有己方子，才可落子。','#32841d','diamond_ring','pointToCenter',[{dx:2,dy:2,need:'own'},{dx:-2,dy:2,need:'own'},{dx:-2,dy:-2,need:'own'},{dx:2,dy:-2,need:'own'}],[]),
    base('tpl_ma','马','象棋「马」的走法：中心八个马步位置任一格有己方子，才可落子。八个邻点取 OR（点集 → 中心）。','#922b2b','triangle_down','pointToCenter',[{dx:1,dy:-2,need:'own'},{dx:2,dy:-1,need:'own'},{dx:2,dy:1,need:'own'},{dx:1,dy:2,need:'own'},{dx:-1,dy:2,need:'own'},{dx:-2,dy:1,need:'own'},{dx:-2,dy:-1,need:'own'},{dx:-1,dy:-2,need:'own'}],[]),
    base('tpl_ju','车','象棋「车」的直线：中心四个正向任一方向，到第一颗己方子（不含）之间没有异方子，即可落子。四条射线取 OR（射线 → 中心）。','#9e9b9b','star5','rayToCenter',[],fourRays),
    base('tpl_pao','炮','象棋「炮」的炮架：中心四个正向任一方向，到第一颗己方子（不含）之间至少有 1 颗异方子，即可落子。四条射线取 OR（射线 → 中心）。','#312020','star4','rayToCenter',[],cannonRays),
    base('tpl_superbing','超级兵','超级兵：中心周围八格任一格有己方子，即可落子。八个邻点取 OR（点集 → 中心）。','#8612c9','asterisk','pointToCenter',[{dx:1,dy:1,need:'own'},{dx:0,dy:1,need:'own'},{dx:-1,dy:1,need:'own'},{dx:-1,dy:0,need:'own'},{dx:-1,dy:-1,need:'own'},{dx:0,dy:-1,need:'own'},{dx:1,dy:-1,need:'own'},{dx:1,dy:0,need:'own'}],[]),
    raylock];
}
function mountainTemplate(){
  return normalizeTemplate(seedTemplates()[0]);
}
function exampleLayout(){
  return [
    {uid:'ex_m1',templateId:'tpl_mountain',cx:2,cy:6},{uid:'ex_m2',templateId:'tpl_mountain',cx:3,cy:6},
    {uid:'ex_m3',templateId:'tpl_mountain',cx:4,cy:6},{uid:'ex_shuai',templateId:'tpl_shuai',cx:5,cy:6},
    {uid:'ex_shi',templateId:'tpl_shi',cx:7,cy:7},{uid:'ex_xiang',templateId:'tpl_xiang',cx:9,cy:9},
    {uid:'ex_ma',templateId:'tpl_ma',cx:5,cy:9},{uid:'ex_ju',templateId:'tpl_ju',cx:11,cy:6},
    {uid:'ex_pao',templateId:'tpl_pao',cx:11,cy:9},{uid:'ex_bing',templateId:'tpl_superbing',cx:8,cy:4}
  ];
}
function buildLibrary(saved,hasSave){
  const out=[mountainTemplate()];const seen={tpl_mountain:true};
  const seedNotes={};for(const s of seedTemplates())seedNotes[s.name]=s.note;
  const source=(hasSave&&Array.isArray(saved)&&saved.length)?saved:seedTemplates();
  for(const raw of source){
    if(!raw||typeof raw!=='object')continue;
    const id=String(raw.id||'').trim();
    if(!id||seen[id]||id==='tpl_mountain')continue;
    const src=deepCopy(raw);src.builtin=false;
    const t=normalizeTemplate(src);
    if(!String(t.name||'').trim())t.name='未命名模板';
    if(!String(t.note||'').trim()&&seedNotes[t.name])t.note=seedNotes[t.name];
    out.push(t);seen[id]=true;
  }
  return out;
}
function restoreInstances(saved,templates,boardSize){
  const ids=new Set(templates.map(t=>t.id));const out=[];const used=new Set();
  for(const raw of (Array.isArray(saved)?saved:[])){
    if(!raw||typeof raw!=='object')continue;
    const tid=String(raw.templateId||'');if(!ids.has(tid))continue;
    const cx=parseInt(raw.cx,10),cy=parseInt(raw.cy,10);
    if(!inBoard(cx,cy,boardSize))continue;
    const key=cx+','+cy;if(used.has(key))continue;used.add(key);
    out.push({uid:String(raw.uid||('inst_saved_'+out.length)),templateId:tid,cx,cy});
  }
  return out;
}

/* ================= 本地存档 / 导入导出 ================= */
const STORE_KEY='dianqi.terrain.v1';
function loadStore(){
  try{const raw=localStorage.getItem(STORE_KEY);if(!raw)return {ok:false,templates:[],instances:[],boardSize:13};
    const p=JSON.parse(raw);return {ok:true,templates:Array.isArray(p.templates)?p.templates:[],instances:Array.isArray(p.instances)?p.instances:[],boardSize:clamp(parseInt(p.boardSize||13,10),3,49)};}catch(e){return {ok:false,templates:[],instances:[],boardSize:13};}
}
function saveStore(templates,instances,boardSize){
  try{localStorage.setItem(STORE_KEY,JSON.stringify({version:1,templates,instances,boardSize:clamp(boardSize,3,49)}));return true;}catch(e){return false;}
}
