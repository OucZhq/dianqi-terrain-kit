/* ===== 点棋 H5 · 规则页 + 自检 ===== */
function renderRulesIntro(){
  const el=$('#rulesBody');if(!el)return;
  el.innerHTML=`
    <div class="rule-card"><h3>一、地形是准入条件，不是棋子</h3>
      <p>先在模板库选模板，再到「布阵与对局」把模板盖在棋盘交叉点上。模板中心不可落子、可能不供气；邻域点可以落子，也可能按方向、截断、计数条件锁住一段。地形本身不占交叉点，也不会被提走。</p></div>
    <div class="rule-card"><h3>二、一个点只能是一个地形的中心</h3>
      <p>一个交叉点只能盖一个地形中心；地形邻域可以重叠，判定时取并集：任一条禁落就整手作废。模板库可用「导入 / 导出」按模板、模板集、布阵、实战四类文件交换；网页版以 JSON 文件保存，浏览器本地也会自动存档。</p></div>
    <div class="rule-card"><h3>三、整手作废，不出现半手</h3>
      <p>落子被任何一条地形规则拦下时，棋盘、轮次、提子数、劫基准都不变化，只增加一次非法手统计。围棋的劫与自杀先按地形过滤后的盘面判定；五子棋不做提子、自杀、劫与终局判定，但地形照样拦。</p></div>
    <div class="rule-card"><h3>四、地形会改变气的算法</h3>
      <p>不供气的中心即使空着也不计作气；射线遇到永禁着点会停止，停止格本身不计入段内；中心 → 点集 / 射线只在中心状态匹配时生效，不匹配时己方 / 异方结果互换，无子始终禁落、任意子始终放行。</p></div>
    <div class="rule-card"><h3>五、特殊形状棋盘是纯对局</h3>
      <p>三角形（6 邻接）与六边形（3 邻接）棋盘不带地形，只验证几何与围棋 / 五子棋本身。双虚着终局，未计分；五子棋连成五子也不自动结束，胜负人工判断。</p></div>
    <div class="rule-card" id="selftestCard"><div class="row"><div class="h3">地形自检</div><span class="spacer"></span><span class="muted" id=stHint>尚未运行</span></div>
      <div class="selftest" id="selftestBody" style="margin-top:6px">点右上「运行自检」把内置几何、地形与对局用例跑一遍。网页版为本地规则引擎自检。</div></div>`;
}
function selftestTpl(id,over){
  return normalizeTemplate({id,name:id,controlMode:'none',center:{x:4,y:4},
    attrs:{permanentForbidden:false,suppliesQi:true,vision:0,spread:1,neighborSurcharge:0},
    color:'#b23b3b',marker:'dot',points:[],rays:[],pointCombine:'OR',rayGroupCombine:'OR',
    conditionMode:'allow',reverse:{enabled:false,centerState:'none'},...deepCopy(over||{})});
}
function selftestRay(over){
  return normalizeRay({dir:'right',cut:{type:'none',ordinal:1,include:false},
    conditions:[{type:'empty',cmp:'>=',value:3}],conditionCombine:'OR',...deepCopy(over||{})});
}
function emptyBoard(n){return new Array(n*n).fill(0);}
function terrainFor(templates,instances,n){return new TerrainEngine(templates.map(normalizeTemplate),instances,n);}
function runSelfTests(){
  const results=[];
  const add=(name,cond,detail='')=>results.push({name,pass:!!cond,detail});
  const eq=(name,a,b)=>{const ok=JSON.stringify(a)===JSON.stringify(b);add(name,ok,ok?'':'实际 '+JSON.stringify(a)+'，期望 '+JSON.stringify(b));};
  const assert=(name,cond,msg)=>{if(!cond)throw new Error(msg||name);};
  const chk=(name,fn)=>{try{fn();add(name,true);}catch(e){add(name,false,e.message||String(e));}};
  try{
    /* 几何 */
    const s3=buildSquare(3);
    add('正方形 3×3：9 个交叉点',s3.n===9);
    add('正方形角点 2 邻接',s3.adj[s3.byLabel['A0']].length===2||s3.adj[0].length===2);
    add('(B,1) 为 4 邻接',s3.adj[4].length===4);
    add('正方形 49×49：2401 点',buildSquare(49).n===2401);
    const t2=buildTriangle(2);
    add('三角形 2 层：19 点',t2.n===19);
    add('三角形中心 6 邻接',t2.adj[0].length===6);
    eq('中心邻接恰为 1A0~1F0',t2.adj[0].map(i=>t2.points[i].label).sort(),['1A0','1B0','1C0','1D0','1E0','1F0']);
    add('三角形 1 层 6 点 / 2 层 12 点',t2.points.filter(p=>p.ring===1).length===6&&t2.points.filter(p=>p.ring===2).length===12);
    const t24=buildTriangle(24);
    add('三角形 24 层：1801 点',t24.n===1801);
    add('「24F23」存在且该扇区 24 点',!!t24.byLabel['24F23']&&t24.points.filter(p=>p.ring===24&&p.sector===5).length===24);
    const t28=buildTriangle(28);
    add('三角形 28 层（上限）：2437 点',t28.n===2437);
    let spokesOk=t28.spokes.length===168;for(const [a,b] of t28.spokes)if(!t28.adj[a].includes(b))spokesOk=false;
    add('三角形分区线 = 6×L 段且都落在格线上',spokesOk,t28.spokes.length+' 段');
    const h1=buildHex(1);
    add('六边形 1 层：24 点',h1.n===24);
    add('中心六边形 6 点均为 3 邻接',h1.points.filter(p=>p.ring===0).every(p=>h1.adj[p.id].length===3));
    add('每层每扇区 2r+1：1 层 3 点',h1.points.filter(p=>p.ring===1&&p.sector===0).length===3);
    add('「0A0」存在',!!h1.byLabel['0A0']);
    const h12=buildHex(12);
    add('六边形 12 层：1014 点',h12.n===1014);
    add('「12F24」存在且该扇区 25 点',!!h12.byLabel['12F24']&&h12.points.filter(p=>p.ring===12&&p.sector===5).length===25);
    const ringCount=(g)=>{const m={};for(const p of g.points)m[p.ring]=(m[p.ring]||0)+1;for(const r in m)if(m[r]!==6*(2*(+r)+1))return false;return Object.keys(m).length===Math.max(...g.points.map(p=>p.ring))+1;};
    add('六边形各环点数 = 6(2r+1)',ringCount(h12));
    add('六边形 19 层（上限）：2400 点',buildHex(19).n===2400);
    add('六边形分区线 = 6 条（0°/60°… 射线）',buildHex(19).guides.length===6);
    add('六边形 19 层各环点数 = 6(2r+1)',ringCount(buildHex(19)));

    /* 纯盘规则 */
    const put=(g,map,b)=>{for(const c of ['1','2'])for(const lbl of (map[c]||[]))g.board[b.byLabel[lbl]]=+c;};
    let b5=buildSquare(5),g=new BoardGame(b5);
    put(g,{1:['B2','D2','C3'],2:['C2']},b5);
    let r=g.playAt(b5.byLabel['C1']);
    add('提子：1 手提 1 子',r.ok&&r.captured===1);
    add('提子后该点清空',g.board[b5.byLabel['C2']]===0);
    add('提子计数入账',g.caps[1]===1);
    g=new BoardGame(b5);put(g,{2:['B0','A1','C1','B2']},b5);r=g.playAt(b5.byLabel['B1']);
    add('禁自杀：不提子且自身无气 → 非法',!r.ok&&r.stage==='suicide');
    add('非法手后盘面不变',g.board[b5.byLabel['B1']]===0&&g.board[b5.byLabel['B0']]===2);
    g=new BoardGame(b5);put(g,{1:['A2','B1','B3','C3'],2:['B2','D2','C1']},b5);r=g.playAt(b5.byLabel['C2']);
    add('先提子后验自杀：提子可解围',r.ok&&r.captured===1);
    g=new BoardGame(b5);put(g,{1:['B1','D1','C0'],2:['C1','B2','C3','D2']},b5);
    const r1=g.playAt(b5.byLabel['C2']);const r2=g.playAt(b5.byLabel['C1']);
    add('劫形：黑提 1 子',r1.ok&&r1.captured===1);
    add('立即回提被禁（KO）',!r2.ok&&r2.stage==='ko');
    add('回提被禁后盘面复原',g.board[b5.byLabel['C2']]===1&&g.board[b5.byLabel['C1']]===0);
    add('劫点提示：黑提子后 C1 被标为劫点',g.findKoPoints().some(p=>p.index===b5.byLabel['C1']));
    const kHash=g.koHash;g.doPass();
    add('虚着不重置劫基准',g.koHash===kHash);
    const r3=g.playAt(b5.byLabel['A4']),r4=g.playAt(b5.byLabel['C1']);
    add('他处落子后回提解禁',r3.ok&&r4.ok&&r4.captured===1);
    const gg=new BoardGame(b5);gg.playAt(b5.byLabel['A2']);
    add('普通落子（未提子）不应有劫点',gg.findKoPoints().length===0);
    g=new BoardGame(b5);g.doPass();g.doPass();add('双虚着终局',g.ended);
    g=new BoardGame(b5);put(g,{1:['B2','D2','C3'],2:['C2']},b5);r=g.playAt(b5.byLabel['C1']);const ok1=r.ok;g.undo();
    add('悔棋恢复盘面与提子数',ok1&&g.board[b5.byLabel['C2']]===2&&g.caps[1]===0);
    const bt=buildTriangle(2),gt=new BoardGame(bt);gt.playAt(bt.byLabel['000']);
    add('三角形中心落子后 6 气',gt.groupAt(bt.byLabel['000']).liberties.length===6);
    const bh=buildHex(1),gh=new BoardGame(bh);gh.playAt(bh.byLabel['0A0']);
    add('六边形层 0 落子后 3 气',gh.groupAt(bh.byLabel['0A0']).liberties.length===3);
    g=new BoardGame(b5,'gomoku');put(g,{2:['B0','A1','C1','B2']},b5);
    add('五子棋：探针不因无气 / 劫被拒',g.probe(b5.byLabel['B1']).ok);
    r=g.playAt(b5.byLabel['B1']);add('五子棋：被围死的点仍可落子（不判自杀）',r.ok&&g.board[b5.byLabel['B1']]===1);
    g=new BoardGame(b5,'gomoku');put(g,{2:['C2'],1:['B2','D2','C3']},b5);r=g.playAt(b5.byLabel['C1']);
    add('五子棋：围住不提子，白子留在盘上',r.ok&&r.captured===0&&g.board[b5.byLabel['C2']]===2);
    add('五子棋：提子计数保持 0',g.caps[1]===0);
    g=new BoardGame(b5,'gomoku');for(const c of ['A0','A1','A2','A3','A4'])g.board[b5.byLabel[c]]=1;g.doPass();g.doPass();
    add('五子棋：双虚着不终局',!g.ended);
    r=g.playAt(b5.byLabel['B0']);add('五子棋：连成五子也不终局',r.ok&&!g.ended);

    /* 地形规则 */
    const N=9;
    chk('山：中心永禁着，落子被拦下',()=>{
      const t=normalizeTemplate({...mountainTemplate(),id:'m',name:'山'});const eng=terrainFor([t],[{templateId:'m',cx:4,cy:4}],N);
      const gm=new TerrainGame(eng,N,'go');assert('山应拦住',!gm.play(4,4).ok);
    });
    chk('山：射线扫到永禁着点停止，停止格不计入',()=>{
      const mt=normalizeTemplate({...mountainTemplate(),id:'m'});
      const rt=selftestTpl('r',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',cut:{type:'empty',ordinal:2,include:false},conditions:[{type:'empty',cmp:'>=',value:1}]})]});
      const eng=terrainFor([mt,rt],[{templateId:'m',cx:6,cy:4},{templateId:'r',cx:4,cy:4}],N);
      const res=eng.evaluateRay(rt.rays[0],4,4,1,emptyBoard(N));
      assert('射线应在山前停止，只剩 1 个空点',res.cells.length===1&&res.cutMissing&&res.cells[0].x===5);
    });
    chk('不供气：空点不充当气，棋团被提走',()=>{
      const t=selftestTpl('q',{attrs:{suppliesQi:false,permanentForbidden:false,vision:0,spread:1,neighborSurcharge:0}});
      const eng=terrainFor([t],[{templateId:'q',cx:4,cy:4}],N);const gm=new TerrainGame(eng,N,'go');
      gm.board[idxOf(4,4,N)]=1;gm.board[idxOf(3,4,N)]=2;gm.board[idxOf(5,4,N)]=2;gm.board[idxOf(4,3,N)]=2;gm.board[idxOf(4,5,N)]=2;
      gm.turn=2;const rem=gm.removeDead(1);assert('应被提',rem.length===1);
    });
    chk('不供气：点上仍可落子，自身的气照常算',()=>{
      const t=selftestTpl('q',{attrs:{suppliesQi:false,permanentForbidden:false,vision:0,spread:1,neighborSurcharge:0}});
      const eng=terrainFor([t],[{templateId:'q',cx:4,cy:4}],N);const gm=new TerrainGame(eng,N,'go');
      assert('落子应通过',gm.play(4,4).ok);assert('白子有 4 气',gm.getGroup(4,4).liberties.length===4);
    });
    chk('点集 → 中心：AND 两个条件都要满足',()=>{
      const t=selftestTpl('and',{controlMode:'pointToCenter',pointCombine:'AND',points:[{dx:1,dy:0,need:'empty'},{dx:0,dy:1,need:'empty'}]});
      const eng=terrainFor([t],[{templateId:'and',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(4,5,N)]=2;
      assert('缺一条件应禁',!eng.evaluateAdmission(4,4,1,b).allowed);
      b=emptyBoard(N);assert('两条件都满足应允许',eng.evaluateAdmission(4,4,1,b).allowed);
    });
    chk('点集 → 中心：OR 任一条件满足即可',()=>{
      const t=selftestTpl('or',{controlMode:'pointToCenter',pointCombine:'OR',points:[{dx:1,dy:0,need:'empty'},{dx:0,dy:1,need:'empty'}]});
      const eng=terrainFor([t],[{templateId:'or',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(4,5,N)]=2;
      assert('任一点空应允许',eng.evaluateAdmission(4,4,1,b).allowed);
    });
    chk('射线：8 个方向，右上对角线从邻接点开始',()=>{
      const t=selftestTpl('d',{controlMode:'rayToCenter',rays:[selftestRay({dir:'upRight',conditions:[{type:'empty',cmp:'>=',value:2}]})]});
      const eng=terrainFor([t],[{templateId:'d',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(5,3,N)]=1;
      const res=eng.evaluateAdmission(4,4,1,b);assert('右上第一格有子应仍可通过',res.allowed);
    });
    chk('射线：遇到棋子不停止，继续扫到盘边',()=>{
      const t=selftestTpl('th',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',conditions:[{type:'empty',cmp:'>=',value:2}]})]});
      const eng=terrainFor([t],[{templateId:'th',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(5,4,N)]=2;b[idxOf(6,4,N)]=2;
      assert('越过棋子后仍有空点',eng.evaluateAdmission(4,4,1,b).allowed);
    });
    chk('射线：截取点含/不含开关',()=>{
      const t=selftestTpl('cut',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',cut:{type:'own',ordinal:1,include:true},conditions:[{type:'empty',cmp:'>=',value:1}]})]});
      const eng=terrainFor([t],[] ,N);let b=emptyBoard(N);b[idxOf(7,4,N)]=1;
      const res=eng.evaluateRay(t.rays[0],4,4,1,b);assert('截取点含入后段内应无空点',res.segment.length===3);
    });
    chk('射线：截取点不到这条射线就不通过',()=>{
      const t=selftestTpl('cm',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',cut:{type:'empty',ordinal:5,include:false},conditions:[{type:'empty',cmp:'>=',value:1}]})]});
      const eng=terrainFor([t],[],N);const res=eng.evaluateRay(t.rays[0],4,4,1,emptyBoard(N));assert('5 个空点应失败',!res.pass&&res.cutMissing);
    });
    chk('射线：第一个任意子截取，三空成立',()=>{
      const t=selftestTpl('any',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',cut:{type:'anyStone',ordinal:1,include:false},conditions:[{type:'empty',cmp:'>=',value:3}]})]});
      const eng=terrainFor([t],[],N);let b=emptyBoard(N);b[idxOf(8,4,N)]=2;assert('三个空点应通过',eng.evaluateRay(t.rays[0],4,4,1,b).pass);
      b=emptyBoard(N);b[idxOf(7,4,N)]=2;assert('两个空点应失败',!eng.evaluateRay(t.rays[0],4,4,1,b).pass);
    });
    chk('射线：射线内判据 AND 两层',()=>{
      const t=selftestTpl('rc',{controlMode:'rayToCenter',rays:[selftestRay({dir:'right',conditionCombine:'AND',conditions:[{type:'empty',cmp:'>=',value:2},{type:'enemy',cmp:'=',value:0}]})]});
      const eng=terrainFor([t],[],N);let b=emptyBoard(N);assert('无子且空≥2 应通过',eng.evaluateRay(t.rays[0],4,4,1,b).pass);b[idxOf(6,4,N)]=2;assert('有敌子应失败',!eng.evaluateRay(t.rays[0],4,4,1,b).pass);
    });
    chk('射线：射线组 AND/OR 外层',()=>{
      const t=selftestTpl('rg',{controlMode:'rayToCenter',rayGroupCombine:'AND',rays:[
        selftestRay({dir:'right',conditions:[{type:'empty',cmp:'>=',value:4}]}),
        selftestRay({dir:'left',conditions:[{type:'empty',cmp:'>=',value:4}]})]});
      const eng=terrainFor([t],[{templateId:'rg',cx:4,cy:4}],N);let b=emptyBoard(N);assert('两侧都空应通过',eng.evaluateAdmission(4,4,1,b).allowed);
      b[idxOf(3,4,N)]=1;assert('一侧有子应失败',!eng.evaluateAdmission(4,4,1,b).allowed);
    });
    chk('点集 / 射线 → 中心：匹配则禁落反向生效',()=>{
      const t=selftestTpl('f',{controlMode:'pointToCenter',conditionMode:'forbid',points:[{dx:1,dy:0,need:'enemy'}]});
      const eng=terrainFor([t],[{templateId:'f',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(5,4,N)]=-1;
      assert('匹配敌子应禁',!eng.evaluateAdmission(4,4,1,b).allowed);
      b=emptyBoard(N);assert('不匹配应允许',eng.evaluateAdmission(4,4,1,b).allowed);
    });
    chk('中心 → 点集：状态不匹配时己方子 / 异方子结果互换',()=>{
      const t=selftestTpl('rev',{controlMode:'centerToPoint',points:[{dx:1,dy:0,result:'own'}],reverse:{enabled:true,centerState:'none'}});
      const eng=terrainFor([t],[{templateId:'rev',cx:4,cy:4}],N);let b=emptyBoard(N);
      assert('中心无子，白方应可落邻点',eng.evaluateAdmission(5,4,-1,b).allowed);
      b[idxOf(4,4,N)]=1;assert('中心黑子，白方邻点应禁',!eng.evaluateAdmission(5,4,-1,b).allowed);
    });
    chk('中心 → 射线：中心状态匹配时锁住截断点之前的受控段',()=>{
      const t=selftestTpl('cr',{controlMode:'centerToRay',rays:[selftestRay({dir:'right',cut:{type:'empty',ordinal:2,include:false},conditions:[{type:'empty',cmp:'>=',value:1}]})],reverse:{enabled:true,centerState:'enemy'}});
      const eng=terrainFor([t],[{templateId:'cr',cx:4,cy:4}],N);let b=emptyBoard(N);b[idxOf(4,4,N)]=1;
      assert('白方在段内应禁',!eng.evaluateAdmission(5,4,-1,b).allowed);
    });
    chk('模式互斥：点集模式不能夹带射线',()=>{
      const v=validateTemplate(selftestTpl('mx',{controlMode:'pointToCenter',points:[{dx:1,dy:0,need:'empty'}],rays:[selftestRay({})]}));assert('应报错',!v.ok);
    });
    chk('模板校验：射线至少一条判据，截取序号必须有效',()=>{
      let v=validateTemplate(selftestTpl('vr',{controlMode:'rayToCenter',rays:[selftestRay({conditions:[]})]}));assert('缺判据应报错',!v.ok);
      v=validateTemplate(selftestTpl('vr2',{controlMode:'rayToCenter',rays:[selftestRay({cut:{type:'empty',ordinal:0,include:false}})]}));assert('序号 0 应报错',!v.ok);
    });
    chk('无控制：只提供中心属性',()=>{
      const t=selftestTpl('plain',{controlMode:'none'});const eng=terrainFor([t],[{templateId:'plain',cx:4,cy:4}],N);assert('允许落子',eng.evaluateAdmission(4,4,1,emptyBoard(N)).allowed);
    });
    chk('叠加：永禁着优先于准入',()=>{
      const mt=normalizeTemplate({...mountainTemplate(),id:'sm'});const pt=selftestTpl('sp',{controlMode:'none'});
      const eng=terrainFor([mt,pt],[{templateId:'sm',cx:4,cy:4},{templateId:'sp',cx:4,cy:4}],N);assert('应禁',!eng.evaluateAdmission(4,4,1,emptyBoard(N)).allowed);
    });
    chk('提子：一次提走所有气为 0 的异色棋团',()=>{
      const eng=terrainFor([],[] ,N),gm=new TerrainGame(eng,N,'go');
      for(const [x,y] of [[4,4],[4,5]])gm.board[idxOf(x,y,N)]=-1;
      for(const [x,y] of [[3,4],[5,4],[4,3],[3,5],[5,5],[4,6]])gm.board[idxOf(x,y,N)]=1;
      const rem=gm.removeDead(-1);assert('应提 2 子',rem.length===2);
    });
    chk('禁自杀：被围死的点不能落子',()=>{
      const eng=terrainFor([],[] ,N),gm=new TerrainGame(eng,N,'go');for(const [x,y] of [[3,4],[5,4],[4,3],[4,5]])gm.board[idxOf(x,y,N)]=2;
      assert('应禁',!gm.play(4,4).ok);
    });
    chk('劫：禁止立即回提',()=>{
      const eng=terrainFor([],[] ,N),gm=new TerrainGame(eng,N,'go');
      const set=(color,pts)=>{for(const [x,y] of pts)gm.board[idxOf(x,y,N)]=color;};
      set(-1,[[4,2],[3,3],[5,3],[4,4]]);set(1,[[3,4],[5,4],[4,5]]);
      assert('黑提',gm.play(4,3).ok&&gm.caps[1]===1);
      assert('白回提被禁',!gm.play(4,4).ok);
    });
    chk('虚着：双方连续虚着结束对局',()=>{
      const eng=terrainFor([],[] ,N),gm=new TerrainGame(eng,N,'go');gm.doPass();gm.doPass();assert('应终局',gm.ended);
    });
    chk('盘外邻域点按“无子”处理',()=>{
      const t=selftestTpl('edge',{controlMode:'pointToCenter',points:[{dx:-4,dy:0,need:'empty'}]});
      const eng=terrainFor([t],[{templateId:'edge',cx:4,cy:4}],N);assert('盘外无子应满足',eng.evaluateAdmission(4,4,1,emptyBoard(N)).allowed);
    });
    chk('模板校验：邻域点超出模板范围应报错',()=>{
      const v=validateTemplate(selftestTpl('bad',{center:{x:0,y:0},controlMode:'pointToCenter',points:[{dx:-1,dy:0,need:'empty'}]}));assert('应报错',!v.ok);
    });
    chk('五子棋：地形仍拦落子，不提子 / 不判自杀·劫 / 不终局',()=>{
      const mt=normalizeTemplate({...mountainTemplate(),id:'gm'});const eng=terrainFor([mt],[{templateId:'gm',cx:4,cy:4}],N);const gm=new TerrainGame(eng,N,'gomoku');
      assert('山应拦',!gm.play(4,4).ok);assert('别处可落',gm.play(3,3).ok);gm.doPass();gm.doPass();assert('不终局',!gm.ended);
    });
    chk('导入导出：单模板往返保真',()=>{
      const t=selftestTpl('rt',{name:'往返',controlMode:'centerToPoint',points:[{dx:1,dy:0,result:'own'}],reverse:{enabled:true,centerState:'own'}});
      const p=templatePayload(t),back=normalizeTemplate(p.template);assert('名称应保留',back.name==='往返');assert('点集应保留',back.points.length===1);
    });
    chk('导入导出：同 id 冲突不覆盖本地模板',()=>{
      const local=[selftestTpl('same',{name:'本地'})];const incoming=[selftestTpl('same',{name:'外来'})];const m=mergeTemplates(local,incoming,false);
      assert('本地名不应变',m.templates[0].name==='本地');assert('应新增一条',m.templates.length===2);
    });
    chk('导入导出：布阵往返 + 模板引用重映射',()=>{
      const t=selftestTpl('s1',{name:'布阵模板'});const payload=setupPayload(9,[{templateId:'s1',cx:3,cy:3}],[t]);
      const m=mergeTemplates([],payload.templates,false);const r=resolveInstances(payload.instances,m.templates,m.idMap,payload.boardSize);
      assert('应导入 1 个地形',r.ok&&r.instances.length===1);
    });
    chk('导入导出：实战往返保留劫',()=>{
      const eng=terrainFor([],[] ,N),gm=new TerrainGame(eng,N,'go');
      for(const [x,y] of [[4,2],[3,3],[5,3]])gm.board[idxOf(x,y,N)]=1;
      for(const [x,y] of [[4,3],[4,4],[3,5],[5,5],[4,6]])gm.board[idxOf(x,y,N)]=-1;
      gm.play(4,5);const p=gamePayload(gm,[],[]);assert('应有盘面',p.state.board.length===81);assert('应保留劫基准',Array.isArray(p.state.baseline));
    });
  }catch(e){add('自检运行中断',false,e.message||String(e));}
  const passed=results.filter(r=>r.pass).length;
  const el=$('#selftestBody'),hint=$('#stHint');
  if(hint){hint.textContent='通过 '+passed+' / '+results.length+(passed===results.length?' · 全部通过':' · 有失败');hint.style.color=passed===results.length?GREEN:RED;}
  if(el)el.innerHTML=`<div class="head" style="color:${passed===results.length?GREEN:RED}">地形与几何自检：通过 ${passed} / ${results.length}</div>`+
    results.map(r=>`<div class="${r.pass?'ok':'bad'}">${r.pass?'✓':'✕'} ${esc(r.name)}${r.detail?'　<span class="muted">'+esc(r.detail)+'</span>':''}</div>`).join('');
  return {passed,total:results.length,results};
}
