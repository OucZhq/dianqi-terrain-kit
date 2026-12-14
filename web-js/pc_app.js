/* ===== 点棋 H5 · PC 端界面 ===== */
const pc={
  view:'menu',tab:'library',templates:[],instances:[],boardSize:13,playMode:0,phase:'setup',
  selectedId:'',game:null,terrain:null,frozenTemplates:[],frozenInstances:[],
  koPoints:[],lastAttempt:{},showOverlays:true,message:'',lanMatch:false,myColor:1,peerReady:false,
  canvas:null,canvasN:0,editor:null,editorCanvas:null,free:null,menuRoom:''
};

const $=(s,r=document)=>r.querySelector(s);
const $$=(s,r=document)=>Array.from(r.querySelectorAll(s));
const app=()=>$('#app');
function toast(msg,ok=true){
  let t=$('#toast');t.textContent=msg;t.className='toast show'+(ok?'':' error');
  clearTimeout(toast._t);toast._t=setTimeout(()=>t.className='toast',ok?2600:3600);
}
function modal(html,cls=''){
  const box=document.createElement('div');box.className='overlay';box.innerHTML=`<div class="modal ${cls}">${html}</div>`;
  box.addEventListener('mousedown',e=>{if(e.target===box&&!box.dataset.lock)closeModal();});
  $('#modals').appendChild(box);return box;
}
function closeModal(el){if(el)el.remove();else $('#modals').innerHTML='';}
function confirmBox(title,body,okText='确定',cancelText='取消'){
  return new Promise(resolve=>{
    const box=modal(`<div class="confirm"><h2>${esc(title)}</h2><p>${esc(body)}</p>
      <div class="row" style="justify-content:center;margin-top:6px">
      <button class="primary" data-ok>${esc(okText)}</button><button data-cancel>${esc(cancelText)}</button></div></div>`,'narrow');
    box.dataset.lock='1';
    box.querySelector('[data-ok]').onclick=()=>{box.remove();resolve(true);};
    box.querySelector('[data-cancel]').onclick=()=>{box.remove();resolve(false);};
  });
}
function resetPcState(){
  const saved=loadStore();
  pc.templates=buildLibrary(saved.templates,!!saved.ok);
  pc.boardSize=clamp(saved.boardSize||13,3,49);
  pc.instances=restoreInstances(saved.instances,pc.templates,pc.boardSize);
  pc.selectedId=pc.templates.length?pc.templates[0].id:'';
  pc.phase='setup';pc.game=null;pc.terrain=null;pc.lastAttempt={};pc.koPoints=[];
  pc.playMode=0;pc.lanMatch=false;pc.myColor=1;
}
function saveAll(){
  if(!saveStore(pc.templates,pc.instances,pc.boardSize))toast('本地存档写入失败，改动可能不会保留。',false);
  renderLibrary();
  if($('#gameSide')&&pc.phase==='setup'){renderTplSelect();renderTplDesc();renderSetupList();}
}

/* ---------- 主菜单 ---------- */
function renderMenu(){
  pc.view='menu';pc.canvas=null;pc.canvasN=0;
  const room=LanNet.active?`<div class="room-bar">${esc(LanNet.roomBar())}</div>`:'';
  app().innerHTML=`<div class="menu">
    <div class="kicker">地形围棋 · 规则沙盒</div>
    <h1>点棋</h1>
    <div class="sub">在棋盘上点出地形，用规则下棋</div>
    <div class="feat">可调方盘 3–49 × 自定义地形模板　|　特殊形状棋盘：三角 / 六边纯对局</div>
    <div class="menu-cards">
      <div class="menu-card" data-go="terrain"><div class="strip" style="background:${GREEN}"></div>
        <h2>地形对局</h2><div class="meta green">方盘 · 4 邻接 · 3–49</div>
        <div class="desc">模板库 · 布阵盖章 · 地形判定链
地形盘可调大小</div><div class="enter green">进入 →</div></div>
      <div class="menu-card" data-go="free"><div class="strip" style="background:${CLAY}"></div>
        <h2>特殊形状棋盘</h2><div class="meta clay">三角形 6 邻接 · 六边形 3 邻接</div>
        <div class="desc">娱乐对局，无地形
进页后可在右侧切换形状与层数</div><div class="enter clay">进入 →</div></div>
      <div class="menu-card" data-go="lan"><div class="strip" style="background:${BLUE}"></div>
        <h2>局域网联机</h2><div class="meta blue">同一 WiFi / 局域网 · 两台电脑</div>
        <div class="desc">地形对局 / 特殊形状棋盘
房主执黑先手，客机执白</div><div class="enter blue">进入 →</div></div>
    </div>
    <div class="menu-foot">左键落子 / 盖章 · 拖拽平移 · 滚轮缩放 · 联机：进页后点「联机」</div>
    <div class="menu-links"><button class="mini" id=btnFeedback>反馈 / 建议</button></div>
    ${room}
  </div>`;
  $$('.menu-card').forEach(card=>card.onclick=()=>{
    const go=card.dataset.go;
    if(go==='terrain')enterTerrain();
    else if(go==='free')enterFree('triangle',6);
    else openLanChooser();
  });
  $('#btnFeedback').onclick=openFeedbackModal;
}
function openLanChooser(){
  const box=modal(`<h2>局域网联机</h2>
    <p class="tip">两台电脑连同一个 WiFi / 局域网：一台开房（房主，执黑），另一台填房主 IP 加入（客机，执白）。端口默认 7777。</p>
    <p class="muted">网页版说明：同一浏览器打开两个标签页，加入方填 127.0.0.1 即可联机；跨设备联机需要本地服务端支持。</p>
    <div class="row"><button class="primary" data-a style="flex:1">地形对局联机</button><button data-b style="flex:1">特殊形状棋盘联机</button></div>
    <div class="row"><span class="muted">首次开房若系统询问防火墙，请允许「专用网络」。</span><span class="spacer"></span><button data-cancel>取消</button></div>`,'narrow');
  box.querySelector('[data-a]').onclick=()=>{box.remove();LanEntry.mode='terrain';enterTerrain();openLanPanel();};
  box.querySelector('[data-b]').onclick=()=>{box.remove();LanEntry.mode='free';enterFree('triangle',6);openLanPanel();};
  box.querySelector('[data-cancel]').onclick=()=>box.remove();
}

/* ---------- 地形页框架 ---------- */
function enterTerrain(){
  if(pc.view!=='terrain'){pc.phase='setup';pc.game=null;pc.terrain=null;pc.lastAttempt={};pc.canvas=null;pc.canvasN=0;}
  pc.view='terrain';
  app().innerHTML=`<div class="app">
    <div class="card topbar">
      <button id=btnMenu>← 菜单</button><div class="sep"></div>
      <div class="h2">地形对局</div><div class="muted">正方形可调盘 3–49</div><div class="sep"></div>
      <div class="tabs">
        <button class="tab" data-tab="library">模板库</button>
        <button class="tab" data-tab="game">布阵与对局</button>
        <button class="tab" data-tab="rules">规则与验收</button>
      </div>
      <span class="spacer"></span><span class="lan-chip" id=lanChip></span><button id=btnFeedback>反馈</button><button id=btnShare>分享码</button><button id=btnLan>联机</button>
    </div>
    <div class="content">
      <div class="page" id=pgLibrary>
        <div class="subhead"><div class="h2">模板库</div><div class="muted">点卡片「编辑」进入编辑器；内置「山」不可改删，保存前实时校验</div>
          <span class="spacer"></span><button class="primary" data-act="new">＋ 新建模板</button>
          <button data-act="impTpl" title="从 JSON 文件读入单个模板">导入模板…</button>
          <button data-act="impSet" title="从 JSON 文件读入整套模板库；同 id 视为更新">导入模板集…</button>
          <button data-act="expSet" id=btnExpSet>导出模板集</button>
          <button data-act="restore">恢复内置示例</button></div>
        <div class="scroll" style="flex:1;min-height:0"><div class="lib-grid" id=libGrid></div></div>
      </div>
      <div class="page hidden" id=pgGame>
        <div class="subhead"><div class="h2">布阵与对局</div>
          <span class="muted" title="网页版通过 JSON 文件导入导出，分为模板 / 模板集 / 布阵 / 实战四类">导入导出按四类分文件夹：模板 / 模板集 / 布阵 / 实战</span>
          <span class="spacer"></span><button data-act="impSetup">导入布阵…</button><button data-act="impGame">导入实战…</button></div>
        <div class="game-body">
          <div class="board-col">
            <div class="card board board-panel"><canvas id=gameCanvas></canvas>
              <div class="wait-cover hidden" id=waitCover><div class="card"><div class="h2">联机中</div><div class="muted">等待房主开局…</div></div></div>
            </div>
            <div class="card chain-card"><div class="chain" id=chain></div><div class="message" id=gameMsg></div></div>
          </div>
          <div class="side" id=gameSide></div>
        </div>
      </div>
      <div class="page hidden" id=pgRules>
        <div class="subhead"><div class="h2">规则与验收</div><span class="spacer"></span><button class="primary" id=btnSelftest>运行自检</button></div>
        <div class="scroll" style="flex:1;min-height:0"><div class="rules-list" id="rulesBody"></div></div>
      </div>
      <div class="card page hidden" id=pgEditor style="padding:12px 14px">
        <div class="subhead"><button id=btnBackLib>← 返回模板库</button><div class="h2">模板编辑器</div><span class="spacer"></span><span class="muted">左侧棋盘可直接点：设中心 / 加点 / 摆子试算</span></div>
        <div class="editor-wrap" id=editorWrap></div>
      </div>
    </div>
  </div>`;
  $('#btnMenu').onclick=()=>{LanNet.clearLocalMatch();renderMenu();};
  $$('.tab').forEach(b=>b.onclick=()=>showTab(b.dataset.tab));
  $('#btnLan').onclick=openLanPanel;
  $('#btnFeedback').onclick=openFeedbackModal;
  $('#btnShare').onclick=openImportShareModal;
  $('#btnBackLib').onclick=()=>{pc.editor=null;showTab('library');};
  $('#btnSelftest').onclick=()=>{const r=runSelfTests();toast(r.passed===r.total?'自检全部通过（'+r.passed+' / '+r.total+'）。':'自检有 '+ (r.total-r.passed) +' 项失败，请看规则页明细。',r.passed===r.total);};
  bindLibraryActions();
  renderLibrary();renderRulesIntro();renderGameSide();
  initGameCanvasWhenVisible();
  showTab(LanEntry.consume()?'game':'library');
  if(LanNet.active)onLanResume();
  updateLanChip();
}
function showTab(tab){
  pc.tab=tab;
  $$('.tab').forEach(b=>b.classList.toggle('active',b.dataset.tab===tab));
  for(const [id,key] of [['pgLibrary','library'],['pgGame','game'],['pgRules','rules'],['pgEditor','editor']])
    $('#'+id).classList.toggle('hidden',key!==tab);
  if(tab==='game'){initGameCanvasWhenVisible();refreshGamePage();}
  if(tab==='rules')renderRulesIntro();
  if(tab==='library')renderLibrary();
}
function initGameCanvasWhenVisible(){
  const cv=$('#gameCanvas');
  if(!cv)return;
  if(!pc.canvas){pc.canvas=new BoardCanvas(cv,{labels:true,onClick:onGameClick,onRight:onGameRight,onHover:onGameHover});}
  if(pc.canvasN!==(pc.phase==='play'&&pc.game?pc.game.n:pc.boardSize)){
    pc.canvasN=pc.phase==='play'&&pc.game?pc.game.n:pc.boardSize;
    pc.canvas.setup(buildSquare(pc.canvasN));
  }
  requestAnimationFrame(()=>{pc.canvas.fit();pc.canvas.draw();});
}

/* ---------- 模板库 ---------- */
function bindLibraryActions(){
  const root=$('#pgLibrary');
  root.onclick=e=>{
    const b=e.target.closest('button[data-act]');if(!b)return;
    const act=b.dataset.act;
    if(act==='new')openEditor(null);
    else if(act==='impTpl')importTemplateFile();
    else if(act==='impSet')importTemplateSetFile();
    else if(act==='expSet')exportTemplateSet();
    else if(act==='restore')restoreSeeds();
  };
}
function renderLibrary(){
  if(!$('#libGrid'))return;
  const grid=$('#libGrid');grid.innerHTML='';
  for(const t of pc.templates){
    const card=document.createElement('div');card.className='tpl-card';
    card.innerHTML=`<div class="tpl-thumb"><canvas></canvas></div>
      <div class="tpl-main">
        <div class="row wrap" style="gap:6px"><div class="tpl-name">${esc(t.name)}</div>
          <span class="badge blue">${esc(CONTROL_MODE_LABELS[t.controlMode]||t.controlMode)}</span>
          ${t.builtin?'<span class="badge clay">内置 · 不可改删</span>':''}</div>
        <div class="tpl-note">${esc(t.note||'')}</div><div class="spacer"></div>
        <div class="tpl-actions">
          <button class="mini" data-use>布阵</button>
          ${t.builtin?'':'<button class="mini" data-edit>编辑</button><button class="mini" data-share>分享</button>'}
          <button class="mini" data-export>导出</button>
          ${t.builtin?'':'<button class="mini" data-del>删除</button>'}
        </div>
      </div>`;
    card.querySelector('[data-use]').onclick=()=>useTemplate(t.id);
    if(!t.builtin){
      card.querySelector('[data-edit]').onclick=()=>openEditor(t.id);
      card.querySelector('[data-share]').onclick=()=>openShareModal(templatePayload(t));
      card.querySelector('[data-del]').onclick=()=>deleteTemplate(t.id);
    }
    card.querySelector('[data-export]').onclick=()=>exportTemplate(t.id);
    grid.appendChild(card);
    const cv=card.querySelector('canvas');
    const bc=new BoardCanvas(cv,{labels:false,interactive:false,background:true});
    bc.setup(buildSquare(11));
    paintTemplatePreview(bc,t,11,5,5);
  }
  const exp=$('#btnExpSet');if(exp)exp.disabled=!pc.templates.some(t=>!t.builtin);
}
function paintTemplatePreview(bc,t,n,cx,cy){
  const col=colorOf(t.color),col2=colorOf(t.color2||t.color);
  bc.centerMarks[idxOf(cx,cy,n)]={color:col,color2:col2,shape:t.marker};
  for(const p of t.points){
    const sx=cx+p.dx,sy=cy+p.dy;if(!inBoard(sx,sy,n))continue;
    bc.pointMarks[idxOf(sx,sy,n)]=col;
  }
  for(const r of t.rays){
    const dv=DIRS[r.dir]||[1,0];let k=1;while(inBoard(cx+dv[0]*k,cy+dv[1]*k,n))k++;k=Math.max(k-1,1);
    bc.arrows.push({x0:cx,y0:-cy,x1:cx+dv[0]*k,y1:-(cy+dv[1]*k),color:col,dash:true});
  }
  bc.draw();
}
function findTpl(id){return pc.templates.find(t=>t.id===id)||null;}
function useTemplate(id){pc.selectedId=id;showTab('game');pc.message='已选中模板，点棋盘盖章。';renderGameMsg();renderSetupSide();}
function deleteTemplate(id){
  const t=findTpl(id);if(!t)return;if(t.builtin){toast('内置模板「'+t.name+'」不可删除。');return;}
  pc.templates=pc.templates.filter(x=>x.id!==id);
  pc.instances=pc.instances.filter(i=>i.templateId!==id);
  if(pc.selectedId===id&&pc.templates.length)pc.selectedId=pc.templates[0].id;
  saveAll();renderLibrary();
}
function restoreSeeds(){
  const seeds=seedTemplates();const byName={};for(const s of seeds)byName[s.name]=s;
  const merged=[],used=new Set();
  for(const t of pc.templates){
    if(byName[t.name]&&!used.has(t.name)){const c=deepCopy(byName[t.name]);c.id=t.id;merged.push(c);used.add(t.name);}
    else if(byName[t.name])continue;else merged.push(t);
  }
  for(const s of seeds)if(!used.has(s.name))merged.push(s);
  pc.templates=merged;
  if(!findTpl(pc.selectedId)&&pc.templates.length)pc.selectedId=pc.templates[0].id;
  saveAll();renderLibrary();toast('内置示例已恢复；自建模板保留。');
}
function openEditor(id){
  let draft;
  if(id){const t=findTpl(id);if(!t)return;if(t.builtin){toast('内置模板「'+t.name+'」不可编辑。');return;}draft=deepCopy(t);}
  else draft={id:uid('tpl_user'),name:'新模板',note:'',controlMode:'none',center:{x:9,y:9},
    attrs:{permanentForbidden:false,suppliesQi:true,vision:0,spread:1,neighborSurcharge:0},
    points:[],rays:[],pointCombine:'OR',rayGroupCombine:'OR',conditionMode:'allow',
    reverse:{enabled:false,centerState:'none'},color:MARKER_PALETTE[0],marker:'dot',builtin:false,
    createdAt:Date.now()/1000,updatedAt:Date.now()/1000};
  pc.editor=new TemplateEditor($('#editorWrap'),draft,pc.templates.map(t=>t.id),saved=>{
    saved.builtin=false;saved.updatedAt=Date.now()/1000;
    const stored=normalizeTemplate(saved);const i=pc.templates.findIndex(t=>t.id===stored.id);
    if(i>=0&&pc.templates[i].builtin){toast('内置模板不可修改。');showTab('library');return;}
    if(i>=0)pc.templates[i]=stored;else pc.templates.push(stored);
    pc.selectedId=stored.id;pc.editor=null;showTab('library');saveAll();toast('模板「'+stored.name+'」已保存。');
  },()=>{pc.editor=null;showTab('library');});
  showTab('editor');
}

/* ---------- 布阵 / 对局 ---------- */
function renderGameSide(){
  const side=$('#gameSide');if(!side)return;
  side.innerHTML=`
    <div class="card" id=setupPanel>
      <div class="h2">布阵</div>
      <div class="col" style="gap:8px;margin-top:8px">
        <div class="field"><span class="muted">玩法</span><select id=modeSel><option value=0>围棋</option><option value=1>五子棋</option></select></div>
        <div class="field"><span class="muted">棋盘边长</span><input type=number id=sizeInput min=3 max=49 value="${pc.boardSize}"><button class="mini" id=btnApplySize>应用</button><span class="muted">3–49</span></div>
        <div class="field"><span class="muted">盖章模板</span><select id=tplSel></select></div>
        <div class="desc" id=tplDesc></div>
        <div class="h3">已盖章</div>
        <div class="list" id=setupList></div>
        <div class="actions"><button class="mini" id=btnExample>示例布局</button><button class="mini" id=btnClear>清空地形</button></div>
        <div class="actions"><button class="mini" id=btnExpSetup>导出布阵…</button><button class="mini" id=btnShareSetup>分享布阵</button></div>
        <button class="primary" id=btnStart style="width:100%">开始对局 →</button>
      </div>
    </div>
    <div class="card hidden" id=playPanel>
      <div class="h2">对局</div>
      <div class="col" style="gap:8px;margin-top:8px">
        <div class="stats" id=playInfo></div>
        <div class="muted" id=playHover>悬停点位查看详情</div>
        <div class="stats" id=playStats></div>
        <div class="checkrow">
          <label class="check"><input type=checkbox id=cbOverlay checked>邻域/辅助线</label>
          <label class="check"><input type=checkbox id=cbLabels checked>坐标</label>
          <label class="check" id=lblQi><input type=checkbox id=cbQi>气数</label>
          <label class="check" id=lblKo><input type=checkbox id=cbKo>劫点</label>
        </div>
        <div class="h3">棋谱</div>
        <div class="list tall" id=playLog></div>
        <div class="actions"><button class="mini" id=btnPass>虚着</button><button class="mini" id=btnUndo>悔棋</button><button class="mini" id=btnRestart>再来一局</button></div>
        <div class="actions"><button class="mini" id=btnExpGame>导出实战…</button><button class="mini" id=btnShareGame>分享实战</button></div>
        <button id=btnBackSetup>← 返回布阵</button>
      </div>
    </div>
    <div class="card hidden" id=waitPanel>
      <div class="h2">联机等待</div>
      <div class="muted">已连接房主，等待房主开局…</div>
      <button class="mini" id=btnLanDisc style="align-self:flex-start">断开联机</button>
    </div>`;
  $('#modeSel').value=String(pc.playMode);
  $('#modeSel').onchange=e=>{onModeSelected(+e.target.value);};
  $('#btnApplySize').onclick=()=>{const v=clamp(parseInt($('#sizeInput').value||pc.boardSize,10),3,49);$('#sizeInput').value=v;if(v!==pc.boardSize){pc.boardSize=v;pc.instances=pc.instances.filter(i=>inBoard(i.cx,i.cy,v));pc.canvasN=0;refreshGamePage();saveAll();}};
  $('#sizeInput').addEventListener('keydown',e=>{if(e.key==='Enter')$('#btnApplySize').click();});
  $('#tplSel').onchange=e=>{const t=pc.templates[+e.target.value];if(t){pc.selectedId=t.id;renderTplDesc();}};
  $('#btnExample').onclick=loadExample;
  $('#btnClear').onclick=()=>{pc.instances=[];refreshGamePage();saveAll();pc.message='已清空全部地形。';renderGameMsg();};
  $('#btnExpSetup').onclick=exportSetup;
  $('#btnShareSetup').onclick=()=>openShareModal(setupPayload(pc.boardSize,pc.instances,pc.templates));
  $('#btnStart').onclick=startGame;
  $('#cbOverlay').onchange=e=>{pc.showOverlays=e.target.checked;refreshCanvas();};
  $('#cbLabels').onchange=e=>{if(pc.canvas){pc.canvas.opts.labels=e.target.checked;pc.canvas.draw();}};
  $('#cbQi').onchange=e=>{if(pc.canvas){pc.canvas.showLibs=e.target.checked&&pc.playMode===0;pc.canvas.draw();}};
  $('#cbKo').onchange=e=>{if(pc.canvas){pc.canvas.showKo=e.target.checked&&pc.playMode===0;pc.canvas.draw();}};
  $('#btnPass').onclick=onPass;
  $('#btnUndo').onclick=onUndo;
  $('#btnRestart').onclick=onRestart;
  $('#btnExpGame').onclick=exportGame;
  $('#btnShareGame').onclick=()=>{if(!pc.game){toast('当前没有对局可分享。',false);return;}openShareModal(gamePayload(pc.game,pc.frozenTemplates,pc.frozenInstances));};
  $('#btnBackSetup').onclick=backToSetup;
  $('#btnLanDisc').onclick=()=>LanNet.leave('已断开，回到单机布阵');
  renderTplSelect();renderTplDesc();renderSetupList();
}
function renderTplSelect(){
  const sel=$('#tplSel');if(!sel)return;
  sel.innerHTML=pc.templates.map((t,i)=>`<option value="${i}">${esc(t.name)}</option>`).join('');
  const i=pc.templates.findIndex(t=>t.id===pc.selectedId);
  sel.value=String(i>=0?i:0);
  if(i<0&&pc.templates.length){pc.selectedId=pc.templates[0].id;sel.value='0';}
}
function renderTplDesc(){
  const el=$('#tplDesc');if(!el)return;const t=findTpl(pc.selectedId);
  el.textContent=t?`模式：${CONTROL_MODE_LABELS[t.controlMode]}${t.note?'\n'+t.note:''}`:'（未选择模板）';
}
function renderSetupList(){
  const box=$('#setupList');if(!box)return;
  if(!pc.instances.length){box.innerHTML='<div class="muted">还没有盖章地形。</div>';return;}
  box.innerHTML=pc.instances.map(i=>{const t=findTpl(i.templateId);return `<div class="li"><span class="muted">${coordLabel(i.cx,i.cy)}</span><span class="blue">${esc(t?t.name:i.templateId)}</span></div>`;}).join('');
}
function onModeSelected(mode){
  if(pc.lanMatch){$('#modeSel').value=String(pc.playMode);toast('联机对局中不能切换玩法，先结束联机。',false);return;}
  pc.playMode=clamp(mode,0,1);
  if(pc.phase==='play'&&pc.terrain){
    pc.game=new TerrainGame(pc.terrain,pc.boardSize,pc.playMode===1?'gomoku':'go');
    pc.lastAttempt={};pc.koPoints=[];refreshGamePage();pc.message='已切换到'+(pc.playMode===1?'五子棋':'围棋')+'规则，重新开局。';
    renderGameMsg();
  }else{updatePlaySwitches();renderChain();}
}
function loadExample(){
  const mapped=[];
  for(const raw of exampleLayout()){
    let t=findTpl(raw.templateId);
    if(!t){const seed=seedTemplates().find(s=>s.id===raw.templateId);if(seed)t=pc.templates.find(x=>x.name===seed.name);}
    if(!t||!inBoard(raw.cx,raw.cy,pc.boardSize))continue;
    mapped.push({uid:raw.uid,templateId:t.id,cx:raw.cx,cy:raw.cy});
  }
  pc.instances=mapped;refreshGamePage();saveAll();pc.message='已载入示例布局，可继续盖章或调整。';renderGameMsg();
}
function refreshGamePage(){
  if(!$('#gameSide'))return;
  const wait=pc.phase==='wait';
  $('#setupPanel').classList.toggle('hidden',wait||pc.phase==='play');
  $('#playPanel').classList.toggle('hidden',wait||pc.phase!=='play');
  $('#waitPanel').classList.toggle('hidden',!wait);
  $('#waitCover').classList.toggle('hidden',!wait);
  if(wait){pc.message='已连接房主，等待房主开局…';renderGameMsg();renderChain();return;}
  if(pc.phase==='setup'){
    $('#sizeInput').value=pc.boardSize;$('#modeSel').value=String(pc.playMode);
    renderTplSelect();renderTplDesc();renderSetupList();
    refreshCanvas();renderChain();renderGameMsg();
  }else{
    updatePlaySwitches();renderPlay();refreshCanvas();renderChain();renderGameMsg();
  }
}
function startGame(){
  if(LanNet.isClient()){pc.message='联机对局由房主开局，请等待房主开始。';renderGameMsg();return;}
  if(LanNet.isHost()&&(!LanNet.linked||!pc.peerReady)){pc.message='房间已开但对手还没加入：等对手进来再开始，或先在「联机」面板里断开。';renderGameMsg();return;}
  const used=pc.instances.filter(i=>findTpl(i.templateId)&&inBoard(i.cx,i.cy,pc.boardSize));
  pc.frozenTemplates=deepCopy(pc.templates);pc.frozenInstances=deepCopy(used);
  pc.terrain=new TerrainEngine(pc.frozenTemplates,pc.frozenInstances,pc.boardSize);
  pc.game=new TerrainGame(pc.terrain,pc.boardSize,pc.playMode===1?'gomoku':'go');
  pc.phase='play';pc.lanMatch=LanNet.isHost()&&LanNet.linked;pc.myColor=1;pc.lastAttempt={};pc.koPoints=[];
  refreshGamePage();
  pc.message=pc.playMode===0?'对局开始：黑先。点空点落子；被拒时看右侧点位详情。':'五子棋开始：黑先，自由落子；地形照样拦，胜负人工。';
  if(pc.lanMatch){LanNet.send('terrain.start',{n:pc.game.n,ruleset:pc.game.ruleset,templates:pc.frozenTemplates,instances:pc.frozenInstances,state:pc.game.snapshot()});pc.message+=' 已把布阵与开局同步给对手。';}
  renderGameMsg();
}
function onRestart(){
  if(!pc.terrain){backToSetup();return;}
  if(pc.lanMatch&&LanNet.isClient()){LanNet.send('terrain.restart',{});return;}
  doRestart();
}
function doRestart(){
  pc.game=new TerrainGame(pc.terrain,pc.boardSize,pc.playMode===1?'gomoku':'go');pc.phase='play';
  pc.lastAttempt={};pc.koPoints=[];refreshGamePage();pc.message='新对局开始，黑先。';renderGameMsg();
  if(pc.lanMatch&&LanNet.isHost())LanNet.send('terrain.start',{n:pc.game.n,ruleset:pc.game.ruleset,templates:pc.frozenTemplates,instances:pc.frozenInstances,state:pc.game.snapshot()});
}
function backToSetup(){
  if(pc.lanMatch&&LanNet.isHost())LanNet.send('terrain.stop',{});
  pc.lanMatch=false;pc.myColor=1;pc.phase='setup';pc.game=null;pc.terrain=null;pc.frozenTemplates=[];pc.frozenInstances=[];pc.lastAttempt={};pc.koPoints=[];
  refreshGamePage();pc.message='回到布阵。可以继续盖章，或重新开始对局。';renderGameMsg();
}
function onPass(){
  if(!pc.game)return;
  if(pc.lanMatch){
    if(pc.game.turn!==pc.myColor){pc.message='还没轮到你。';renderGameMsg();return;}
    if(LanNet.isClient()){LanNet.send('terrain.pass',{});return;}
  }
  doPass();
}
function doPass(){
  const r=pc.game.doPass();if(!r.ok){pc.message=r.msg||'对局已结束';renderGameMsg();return;}
  pc.lastAttempt={ok:true,pass:true,result:pc.game.result};refreshGamePage();
  pc.message='虚着。轮到'+(pc.game.turn===1?'黑':'白')+'方。';renderGameMsg();broadcastState(pc.lastAttempt);
}
async function onUndo(){
  if(!pc.game)return;
  if(pc.lanMatch){
    if(!pc.game.ownsLastMove(pc.myColor)){pc.message='只能悔自己刚下的一手。'+(pc.game.moveSerial()===0?'':'最后一手是对方的，不能替对方悔棋。');renderGameMsg();return;}
    if(LanNet.isClient()){LanNet.send('terrain.undo',{serial:pc.game.moveSerial()});pc.message='已请求悔棋，等房主同意。';renderGameMsg();}
    else{LanNet.send('terrain.undoRequest',{serial:pc.game.moveSerial()});pc.message='已请求悔棋，等对手同意。';renderGameMsg();}
    return;
  }
  doUndo();
}
function doUndo(note='已悔棋，回到上一手。'){
  const r=pc.game.undo();if(!r.ok){pc.message='没有可悔的棋。';renderGameMsg();return;}
  pc.lastAttempt={};refreshGamePage();pc.message=note;renderGameMsg();broadcastState({});
}
function updatePlaySwitches(){
  const isGo=pc.playMode===0;
  const q=$('#lblQi'),k=$('#lblKo');if(q)q.style.display=isGo?'':'none';if(k)k.style.display=isGo?'':'none';
  if(pc.canvas){pc.canvas.opts.labels=$('#cbLabels')?$('#cbLabels').checked:true;
    pc.canvas.showLibs=isGo&&$('#cbQi')?$('#cbQi').checked:false;
    pc.canvas.showKo=isGo&&$('#cbKo')?$('#cbKo').checked:false;}
}
function renderPlay(){
  const g=pc.game;if(!g)return;
  const turnName=g.turn===1?'黑方':'白方',isGo=pc.playMode===0;
  const lines=['玩法：'+(isGo?'围棋':'五子棋'),g.ended?'已终局':turnName+'落子'];
  if(pc.lanMatch)lines.push('联机：你执'+(pc.myColor===1?'黑':'白')+(g.ended||g.turn===pc.myColor?'':' · 等待对方'));
  if(isGo){
    const ko=pc.koPoints.length?pc.koPoints.map(p=>coordLabel(p.x,p.y)).join('、'):'—';
    lines.push('第 '+g.moveNo+' 手 · 提子 黑 '+g.caps[1]+' / 白 '+g.caps[-1]);
    lines.push('劫点：'+ko);
  }else lines.push('第 '+g.moveNo+' 手');
  lines.push(g.result);
  $('#playInfo').textContent=lines.join('\n');
  let nb=0,nw=0;for(const v of g.board){if(v===1)nb++;else if(v===-1)nw++;}
  if(isGo){
    const visited={};let groups=0,singles=0,libSum=0;
    for(let y=0;y<g.n;y++)for(let x=0;x<g.n;x++){
      const i=idxOf(x,y,g.n);if(g.board[i]===0||visited[i])continue;
      const gr=g.getGroup(x,y);groups++;libSum+=gr.liberties.length;if(gr.stones.length===1)singles++;
      for(const s of gr.stones)visited[idxOf(s[0],s[1],g.n)]=true;
    }
    const fill=100*(nb+nw)/(g.n*g.n),avg=libSum/Math.max(groups,1);
    $('#playStats').textContent='黑子 / 白子：'+nb+' / '+nw+'\n棋团：'+groups+' · 单子：'+singles+' · 平均气：'+avg.toFixed(2)+'\n填盘率：'+fill.toFixed(1)+'%';
  }else $('#playStats').textContent='黑子 / 白子：'+nb+' / '+nw+'\n虚着：'+g.passes;
  $('#playLog').innerHTML=g.log.map(m=>{
    if(m.type==='pass')return '<div class="li"><span class="muted">·</span><span class="muted">虚着</span></div>';
    return `<div class="li"><span class="dot-stone ${m.color===1?'b':'w'}"></span><span>${esc(m.label??'—')}</span>${m.captured>0?`<span class="gold">提 ${m.captured}</span>`:''}</div>`;
  }).join('');
  updatePlaySwitches();
}
function renderChain(){
  if(!$('#chain'))return;
  const steps=pc.playMode===1?['盘内','空点','地形']:['盘内','空点','地形','提子','自杀','回提'];
  if(!pc.lastAttempt||!Object.keys(pc.lastAttempt).length){$('#chain').textContent='判定链：'+steps.join(' → ');return;}
  if(pc.lastAttempt.ok){$('#chain').textContent='判定链：'+steps.join(' → ')+'  ✓ 全部通过';return;}
  const map={out:0,occupied:1,terrain:2};
  if(pc.playMode===0){map.suicide=4;map.ko=5;}
  const fail=map[pc.lastAttempt.stage]??2;
  $('#chain').textContent='判定链：'+steps.map((s,i)=>s+(i<fail?'✓':i===fail?'✗':'·')).join(' → ');
}
function renderGameMsg(){const el=$('#gameMsg');if(el)el.textContent=pc.message||'';}
function refreshCanvas(){
  if(!pc.canvas)return;
  const n=pc.phase==='play'&&pc.game?pc.game.n:pc.boardSize;
  if(pc.canvasN!==n){pc.canvasN=n;pc.canvas.setup(buildSquare(n));}
  const c=pc.canvas;
  if(pc.phase==='play'&&pc.game){
    for(let i=0;i<pc.game.board.length;i++)c.stones[i]=pc.game.board[i];
    c.lastMove=pc.game.lastMove?{x:idxOf(pc.game.lastMove.x,pc.game.lastMove.y,n),color:pc.game.lastMove.color}:null;
    const terr=pc.terrain;applyTerrainMarks(terr,n,pc.game.board,pc.game.turn);
    pc.koPoints=pc.playMode===1?[]:pc.game.findKoPoints();
    c.koPoints={};for(const p of pc.koPoints)c.koPoints[idxOf(p.x,p.y,n)]=true;
    c.libCounts=pc.playMode===0?pc.game.getQiMap():{};
  }else{
    c.stones.fill(0);c.lastMove=null;c.libCounts={};c.koPoints={};c.inspectGroup={};
    applyTerrainMarks(pc.terrain||new TerrainEngine(pc.templates,pc.instances,n),n,new Array(n*n).fill(0),1);
  }
  c.draw();
}
function applyTerrainMarks(terr,n,board,mover){
  const c=pc.canvas;if(!c)return;
  c.forbidden={};c.noQi={};c.scope={};c.centerMarks={};c.pointMarks={};c.pointLabels={};c.arrows=[];
  const overlayOn=pc.phase!=='play'||pc.showOverlays;
  const centerIdx={},claims={};
  for(const inst of terr.instances){
    const t=terr.getTemplate(inst.templateId);if(!t)continue;
    const cx=inst.cx,cy=inst.cy;if(!inBoard(cx,cy,n))continue;
    const col=colorOf(t.color),col2=colorOf(t.color2||t.color),ci=idxOf(cx,cy,n);
    centerIdx[ci]=true;c.centerMarks[ci]={color:col,color2:col2,shape:t.marker};
    if(overlayOn){
      const owner=cx+','+cy;
      for(const p of t.points){const sx=cx+p.dx,sy=cy+p.dy;if(!inBoard(sx,sy,n))continue;addClaim(claims,owner,col,idxOf(sx,sy,n));}
      if(t.controlMode==='centerToRay'){
        for(const r of t.rays){
          const res=terr.evaluateRay(r,cx,cy,mover,board);let ex=cx,ey=cy;
          if(res.cutFound){ex=res.cutX;ey=res.cutY;}else if(res.cells.length){ex=res.cells[res.cells.length-1].x;ey=res.cells[res.cells.length-1].y;}
          if(res.pass)for(const cell of res.segment)addClaim(claims,owner,col,idxOf(cell.x,cell.y,n));
          if(ex===cx&&ey===cy)continue;
          c.arrows.push({x0:cx,y0:-cy,x1:ex,y1:-ey,color:col,dash:true,label:''});
        }
      }else if(t.controlMode==='rayToCenter'){
        for(const r of t.rays){
          const dv=DIRS[r.dir];if(!dv)continue;let k=1,lx=cx,ly=cy;
          while(inBoard(cx+dv[0]*k,cy+dv[1]*k,n)){lx=cx+dv[0]*k;ly=cy+dv[1]*k;k++;}
          if(lx===cx&&ly===cy)continue;
          c.arrows.push({x0:cx,y0:-cy,x1:lx,y1:-ly,color:col,dash:true,label:''});
        }
      }
    }
  }
  if(overlayOn){
    for(const pi in claims){if(centerIdx[pi])continue;const cd=claims[pi];c.pointMarks[pi]=Object.keys(cd.owners).length>1?'#ffffff':cd.color;}
  }
  for(let y=0;y<n;y++)for(let x=0;x<n;x++){
    const i=idxOf(x,y,n);if(terr.isPermanentForbidden(x,y))c.forbidden[i]=true;if(terr.isNoQi(x,y))c.noQi[i]=true;
  }
  if(overlayOn&&pc.phase==='play'&&n<=25){
    for(let y=0;y<n;y++)for(let x=0;x<n;x++){
      const i=idxOf(x,y,n);if(board[i]!==0||centerIdx[i])continue;
      if(!terr.evaluateAdmission(x,y,mover,board).allowed)c.forbidden[i]=true;
    }
  }
}
function addClaim(claims,owner,col,i){
  if(!claims[i])claims[i]={owners:{},color:col};claims[i].owners[owner]=true;
}
function onGameClick(id){
  if(pc.phase==='setup'){
    const t=findTpl(pc.selectedId);if(!t){pc.message='先在模板库选一个模板。';renderGameMsg();return;}
    const x=id%pc.boardSize,y=Math.floor(id/pc.boardSize);
    if(pc.instances.some(i=>i.cx===x&&i.cy===y)){pc.message='这个点已经有一个地形中心了；一个点只能是一个地形的中心（可以落在别的地形邻域上）。';renderGameMsg();return;}
    pc.instances.push({uid:uid('inst'),templateId:t.id,cx:x,cy:y});
    refreshGamePage();saveAll();pc.message='已把「'+t.name+'」盖在 '+coordLabel(x,y)+'。';renderGameMsg();return;
  }
  if(pc.phase==='wait'){pc.message='等待房主开局…';renderGameMsg();return;}
  if(!pc.game||pc.game.ended){pc.message='对局已经结束，点“再来一局”或“返回布阵”。';renderGameMsg();return;}
  const x=id%pc.game.n,y=Math.floor(id/pc.game.n);
  if(pc.lanMatch&&pc.game.turn!==pc.myColor){pc.message='还没轮到你落子（你执'+(pc.myColor===1?'黑':'白')+'）。';renderGameMsg();return;}
  if(pc.lanMatch&&LanNet.isClient()){LanNet.send('terrain.play',{x,y});return;}
  doPlay(x,y);
}
function doPlay(x,y){
  const r=pc.game.play(x,y);pc.lastAttempt=r;
  if(r.ok){
    const cn=r.move.color===-1?'白':'黑';
    pc.message=cn+' '+(r.move.label??'—')+' 落子'+(r.captured>0?'，提 '+r.captured+' 子':'')+'。';
  }else pc.message=describeFailure(r);
  refreshGamePage();renderGameMsg();broadcastState(r);
}
function describeFailure(r){
  switch(r.stage){
    case 'terrain':{
      const adm=r.admission||{};
      if(!adm.reasons||!adm.reasons.length)return '地形准入未通过。整手作废。';
      if(adm.hard)return '地形永禁着。整手作废，棋盘没有变化。';
      return '地形准入未通过：'+adm.reasons.slice(0,2).map(x=>'「'+x.templateName+'」'+x.message).join('；')+'。整手作废。';
    }
    case 'suicide':return '禁自杀：落子后己方无气。整手作废。';
    case 'ko':return '禁回提：盘面与劫基准相同。整手作废。';
    case 'occupied':return '这个点已经有棋子了。';
    case 'out':return '落子点在棋盘外。';
    case 'ended':return '对局已经结束。';
  }
  return r.msg||'落子没有通过。';
}
function onGameRight(id){
  if(pc.phase!=='setup')return;
  const x=id%pc.boardSize,y=Math.floor(id/pc.boardSize);
  const idx=pc.instances.findIndex(i=>i.cx===x&&i.cy===y);
  if(idx<0){pc.message='这个点没有可以移除的地形。';renderGameMsg();return;}
  const inst=pc.instances[idx],t=findTpl(inst.templateId);
  pc.instances.splice(idx,1);refreshGamePage();saveAll();
  pc.message='已移除 '+coordLabel(x,y)+' 上的「'+(t?t.name:'地形')+'」。';renderGameMsg();
}
function onGameHover(id){
  if(!pc.canvas)return;
  if(id<0){pc.canvas.ghost={};pc.canvas.inspectGroup={};const ph=$('#playHover');if(ph)ph.textContent='悬停点位查看详情';pc.canvas.draw();return;}
  if(pc.phase==='setup'){
    const t=findTpl(pc.selectedId);if(!t){pc.canvas.ghost={};pc.canvas.draw();return;}
    const x=id%pc.boardSize,y=Math.floor(id/pc.boardSize);
    const points=[];for(const p of t.points){const nx=x+p.dx,ny=y+p.dy;if(inBoard(nx,ny,pc.boardSize))points.push({dx:p.dx,dy:p.dy});}
    pc.canvas.ghost={template:true,color:t.color,color2:t.color2||t.color,marker:t.marker,points,rays:t.rays.map(r=>r.dir),ok:true};
    pc.canvas.draw();return;
  }
  if(!pc.game)return;
  const n=pc.game.n,x=id%n,y=Math.floor(id/n),i=idxOf(x,y,n),lbl=coordLabel(x,y),ph=$('#playHover');
  if(pc.game.board[i]!==0){
    const cn=pc.game.board[i]===1?'黑':'白';pc.canvas.ghost={};
    if(pc.playMode===1){pc.canvas.inspectGroup={};if(ph)ph.textContent=lbl+' · '+cn+'子（已落子）';pc.canvas.draw();return;}
    const g=pc.game.getGroup(x,y);pc.canvas.inspectGroup={stones:g.stones.map(s=>idxOf(s[0],s[1],n)),liberties:g.liberties};
    if(ph)ph.textContent=lbl+' · '+cn+'棋团 '+g.stones.length+' 子 · 气 '+g.liberties.length;pc.canvas.draw();return;
  }
  const probe=pc.game.probe(x,y);pc.canvas.inspectGroup={};
  pc.canvas.ghost={color:pc.game.turn,ok:!!probe.ok};
  if(ph)ph.textContent=lbl+' · '+(probe.ok?'空点 · 可落子':reasonText(probe.stage));
  pc.canvas.draw();
}
function reasonText(stage){return {out:'盘外',occupied:'已有棋子',terrain:'地形准入不通过',suicide:'禁自杀：落子后己方无气',ko:'回提被禁止（劫）',ended:'对局已结束',turn:'还没轮到这一方'}[stage]||stage;}

/* ---------- 联机 UI ---------- */
function updateLanChip(){
  const el=$('#lanChip');if(!el)return;
  let text='';
  if(pc.lanMatch)text='联机 · '+(pc.myColor===1?'房主（黑）':'客机（白）');
  else if(LanNet.isHost())text='联机 · 房主'+(LanNet.linked?'（对手已加入）':'（等待对手）');
  else if(LanNet.isClient())text='联机 · 客机（等待开局）';
  el.textContent=text;el.style.display=text?'':'none';
}
function openLanPanel(){
  LanEntry.mode=pc.view==='free'?'free':'terrain';
  const existing=$('#lanModal');if(existing)return;
  const box=modal(`<div id=lanModal><h2>局域网联机</h2>
    <p class="tip">房主执黑先手，客机执白；棋盘、玩法、地形布阵都由房主决定，客机自动同步。同一台电脑双开测试时，加入方填 127.0.0.1。</p>
    <div class="group"><div class="h3">开房（房主）</div><div class="row"><span class="muted">端口</span><input type=number id=lanPort value="7777" min=1024 max=65535 style="width:110px"><button class="primary" id=lanHost>创建房间</button><span class="muted">两端端口要一致</span></div><div class="muted" id=lanAddr></div></div>
    <div class="group"><div class="h3">加入（客机）</div><div class="row"><input id=lanIp placeholder="房主 IP，例如 192.168.1.5" style="flex:1"><button id=lanJoin>加入房间</button></div></div>
    <div class="group"><div class="row"><span class="green small">状态</span><div id=lanStatus style="flex:1"></div></div></div>
    <div class="row"><button class="mini" id=lanLeave style="display:none">断开联机</button><span class="spacer"></span><button id=lanClose>关闭</button></div>
    <p class="muted">网页版：同一浏览器双标签页即可测试联机；跨设备需本地服务端。</p></div>`,'narrow');
  const refresh=()=>{
    const st=$('#lanStatus');if(!st)return;
    st.textContent=LanNet.status;st.style.color=LanNet.linked?'var(--green)':LanNet.active?'var(--clay)':'var(--muted)';
    $('#lanHost').disabled=LanNet.active;$('#lanJoin').disabled=LanNet.active;
    $('#lanPort').disabled=LanNet.active;$('#lanIp').disabled=LanNet.active;
    $('#lanLeave').style.display=LanNet.active?'':'none';
    $('#lanAddr').textContent=LanNet.isHost()?('本机地址（让对方填这个）：127.0.0.1:'+LanNet.port):LanNet.isClient()?('房主：'+LanNet.hostIp+':'+LanNet.port):'';
  };
  $('#lanHost').onclick=()=>{const r=LanNet.hostRoom(parseInt($('#lanPort').value,10),LanEntry.mode);if(!r.ok){$('#lanStatus').textContent=r.error;return;}refresh();};
  $('#lanJoin').onclick=()=>{const r=LanNet.joinRoom($('#lanIp').value,parseInt($('#lanPort').value,10),LanEntry.mode);if(!r.ok){$('#lanStatus').textContent=r.error;return;}refresh();};
  $('#lanLeave').onclick=()=>{LanNet.leave('已断开，回到单机对局');refresh();};
  $('#lanClose').onclick=()=>box.remove();
  LanNet.onChange=refresh;refresh();
}
function broadcastState(attempt={}){
  if(!pc.lanMatch||!LanNet.isHost()||!pc.game)return;
  LanNet.send('terrain.state',{state:pc.game.snapshot(),note:pc.message,attempt:pruneAttempt(attempt)});
}
function pruneAttempt(r){
  if(!r||!Object.keys(r).length)return {};
  if(r.ok)return {ok:true,pass:!!r.pass};
  const adm=r.admission||{};
  return {ok:false,stage:r.stage||'',admission:{hard:!!adm.hard,reasons:(adm.reasons||[]).map(x=>({templateName:x.templateName,message:x.message}))}};
}
function onLanResume(){
  updateLanChip();
  if(LanNet.isClient()&&pc.phase==='setup'){pc.phase='wait';refreshGamePage();}
  if(LanNet.isHost()){toast('联机房间仍在（端口 '+LanNet.port+'），等对手加入。');}
}
function applyRemoteGame(msg){
  if(!msg||!msg.state)return;
  const n=msg.state.board?Math.round(Math.sqrt(msg.state.board.length)):pc.boardSize;
  if(!pc.game||pc.game.n!==n){
    pc.boardSize=n;
    if(!pc.terrain||pc.terrain.n!==n)pc.terrain=new TerrainEngine(pc.frozenTemplates,pcsafeInstances(),n);
    pc.game=new TerrainGame(pc.terrain,n,pc.playMode===1?'gomoku':'go');
    pc.canvasN=0;
  }
  pc.phase='play';pc.lanMatch=true;pc.game.restore(msg.state);pc.lastAttempt=msg.attempt||{};
  if(msg.note)pc.message=msg.note;
  refreshGamePage();updateLanChip();
}
function pcsafeInstances(){return (pc.frozenInstances&&pc.frozenInstances.length)?pc.frozenInstances:pc.instances;}
