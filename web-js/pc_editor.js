/* ===== 点棋 H5 · 模板编辑器 ===== */
const DIR_LABELS_CN=DIR_LABELS;
class TemplateEditor{
  constructor(root,draft,existingIds,onSave,onClose){
    this.root=root;this.onSave=onSave;this.onClose=onClose;this.existing=existingIds;
    this.draft=normalizeTemplate(deepCopy(draft));this.draft.builtin=false;
    const c=this.draft.center||{x:9,y:9};
    let need49=c.x>18||c.y>18||c.x<0||c.y<0;
    for(const p of this.draft.points){const px=c.x+p.dx,py=c.y+p.dy;if(px<0||py<0||px>18||py>18){need49=true;break;}}
    this.boardSize=need49?49:19;
    this.center={x:clamp(c.x,0,this.boardSize-1),y:clamp(c.y,0,this.boardSize-1)};
    this.draft.center={...this.center};
    if(!MARKER_SHAPES.includes(this.draft.marker)&&this.draft.marker!=='mountain')this.draft.marker='dot';
    this.editorMode='center';this.stones=new Array(this.boardSize*this.boardSize).fill(0);
    this._build();
    this._bind();
    this.setEditorMode('center');
    this.syncPreview();this.updateStatus();
  }
  _build(){
    this.root.innerHTML=`<div class="editor-left">
      <div class="card board editor-board"><canvas id="edCanvas"></canvas></div>
      <div class="seg"><span class="muted">预览盘</span>
        <select id="edSize" style="width:92px"><option value="19">19 路</option><option value="49">49 路</option></select>
        <button class="tab" data-editmode="center">设中心</button>
        <button class="tab" data-editmode="point">加点</button>
        <button class="tab" data-editmode="stone">摆子试算</button>
      </div>
      <div class="muted" id="edHint" style="line-height:1.6"></div>
      <div class="muted" id="edInfo"></div>
    </div>
    <div class="editor-right">
      <div class="form" id="edForm">
        <div class="group"><div class="h3">基础信息</div>
          <div class="point-row"><span class="muted" style="width:52px">名称</span><input id="edName" style="flex:1" value="${esc(this.draft.name||'')}"></div>
          <div class="muted">说明</div><input id="edNote" value="${esc(this.draft.note||'')}">
          <div class="point-row"><span class="muted" style="width:52px">玩法模式</span><select id="edMode" style="flex:1">${CONTROL_MODES.map(m=>`<option value="${m}">${CONTROL_MODE_LABELS[m]}</option>`).join('')}</select></div>
          <div class="point-row"><span class="muted" style="width:52px">标记颜色</span><input type="color" id="edColor" value="${esc(this.draft.color)}"><span class="muted">点色块开色环</span></div>
          <div class="swatches" id="edSwatches">${MARKER_PALETTE.map(c=>`<button class="swatch" data-color="${c}" style="background:${c}" title="${c}"></button>`).join('')}</div>
          <div class="point-row"><span class="muted" style="width:52px">标记形状</span><button class="shape-btn" id="edShapeBtn"><canvas width="72" height="30"></canvas></button><span class="muted">点开图形表选择</span></div>
          <div id="edShapePanel" class="hidden group"><div class="h3" style="font-size:13px">标记形状</div><div class="muted">点图形选中，共 ${MARKER_SHAPES.length} 种</div><div class="shape-grid" id="edShapeGrid"></div></div>
        </div>
        <div class="group"><div class="h3">中心属性</div>
          <label class="check"><input type="checkbox" id="edSupply" ${this.draft.attrs.suppliesQi?'checked':''}>中心点供气（关闭后该点空着时不计作气）</label>
          <div class="muted">永禁着只由内置「山」提供；玩家模板统一按条件准入。</div>
        </div>
        <div class="group hidden" id="edReverseGroup">
          <div class="h3" id="edRevTitle">配置中心状态（中心 → 点集 / 射线）</div>
          <div class="muted" id="edRevHint"></div>
          <div class="point-row"><span class="muted">中心状态</span><select id="edRevState">${REVERSE_STATES.map(k=>`<option value="${k}">${REVERSE_STATE_LABELS[k]}</option>`).join('')}</select></div>
        </div>
        <div class="group hidden" id="edPointGroup">
          <div class="h3">点集 → 中心：邻点需要满足的条件</div>
          <div class="muted">在左侧棋盘切到「加点」后点选位置；点错右键删除，或点行尾 ✕。</div>
          <div id="edPointRows" class="col" style="gap:6px"></div>
          <div class="point-row"><span class="muted">点集之间</span><select id="edPointCombine">${Object.entries(POINT_COMBINE_LABELS).map(([k,v])=>`<option value="${k}">${v}</option>`).join('')}</select></div>
        </div>
        <div class="group hidden" id="edControlledGroup">
          <div class="h3">中心控制点集：邻点点集与结果</div>
          <div class="muted">每点单独设结果：无子＝禁落；己方子 / 异方子只许一方；任意子＝不限（不匹配时己方 / 异方互换）。</div>
          <div id="edControlledRows" class="col" style="gap:6px"></div>
        </div>
        <div class="group hidden" id="edRayGroup">
          <div class="h3" id="edRayTitle">射线 → 中心：方向扫描条件</div>
          <div class="muted" id="edRayHint"></div>
          <div id="edRayRows" class="col" style="gap:8px"></div>
          <button class="mini" id="edAddRay" style="align-self:flex-start">＋ 加射线</button>
          <div class="point-row" id="edRayCombineRow"><span class="muted">射线之间</span><select id="edRayCombine">${Object.entries(RAY_COMBINE_LABELS).map(([k,v])=>`<option value="${k}">${v}</option>`).join('')}</select></div>
        </div>
        <div class="group hidden" id="edCondGroup">
          <div class="h3">匹配方式（点集 / 射线 → 中心）</div>
          <div class="muted">条件匹配时中心是否可落；不匹配时自动取反。</div>
          <select id="edCondMode">${Object.entries(CONDITION_MODE_LABELS).map(([k,v])=>`<option value="${k}">${v}</option>`).join('')}</select>
        </div>
        <div class="group"><div class="h3">模板识别</div><div class="muted">颜色与形状只影响显示：布阵和对局时按此绘制中心标记。</div></div>
      </div>
      <div class="footer"><div class="status" id="edStatus"></div><div class="try" id="edTry"></div>
        <div class="actions"><button class="primary" id="edSave">保存模板</button><button id="edCancel">取消</button></div></div>
    </div>`;
    this.board=new BoardCanvas($('#edCanvas'),{labels:true,onClick:id=>this._onBoardClick(id),onRight:id=>this._onBoardRight(id),onHover:id=>this._onBoardHover(id)});
    this.board.setup(buildSquare(this.boardSize));
    $('#edSize').value=String(this.boardSize);
    $('#edMode').value=this.draft.controlMode;
    $('#edPointCombine').value=this.draft.pointCombine;
    $('#edRayCombine').value=this.draft.rayGroupCombine;
    $('#edCondMode').value=this.draft.conditionMode;
    $('#edRevState').value=this.draft.reverse.centerState;
    this._buildShapeGrid();
    this._renderExistingRows();
    this._refreshShapeBtn();
    this._applyModeVisibility();
  }
  _buildShapeGrid(){
    const g=$('#edShapeGrid');g.innerHTML='';
    for(const s of MARKER_SHAPES){
      const b=document.createElement('button');b.className='shape-cell';b.dataset.shape=s;b.title=MARKER_LABELS[s]||s;
      const cv=document.createElement('canvas');cv.width=40;cv.height=40;cv.className='shape-glyph';b.appendChild(cv);g.appendChild(b);
      this._paintGlyph(cv,s,this.draft.color);
    }
  }
  _paintGlyph(cv,shape,color){
    const ctx=cv.getContext('2d');const dpr=devicePixelRatio||1;
    cv.width=cv.clientWidth*dpr||40*dpr;cv.height=cv.clientHeight*dpr||40*dpr;
    ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,40,40);
    BoardCanvas.prototype.marker.call({ctx},20,20,13,shape,color,1,color);
  }
  _refreshShapeBtn(){
    const cv=$('#edShapeBtn canvas');if(!cv)return;
    const dpr=devicePixelRatio||1;cv.width=72*dpr;cv.height=30*dpr;
    const ctx=cv.getContext('2d');ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,72,30);
    BoardCanvas.prototype.marker.call({ctx},36,15,10,this.draft.marker,this.draft.color,1,this.draft.color2||this.draft.color);
  }
  _renderExistingRows(){
    this._clearRows($('#edPointRows'));this._clearRows($('#edControlledRows'));this._clearRows($('#edRayRows'));
    const mode=this.draft.controlMode;
    if(mode==='pointToCenter')for(const p of this.draft.points)this._addPointRow($('#edPointRows'),p,'need');
    if(mode==='centerToPoint')for(const p of this.draft.points)this._addPointRow($('#edControlledRows'),p,'result');
    if(mode==='rayToCenter'||mode==='centerToRay')for(const r of this.draft.rays)this._addRayCard(r);
  }
  _clearRows(box){if(box)box.innerHTML='';}
  _bind(){
    const root=this.root;
    $('#edName').oninput=()=>this.updateStatus();
    $('#edNote').oninput=()=>this.updateStatus();
    $('#edMode').onchange=()=>this._onModeChanged();
    $('#edColor').oninput=e=>{this.draft.color=e.target.value;this._refreshAllPreviews();};
    $('#edSwatches').onclick=e=>{const b=e.target.closest('[data-color]');if(!b)return;this.draft.color=b.dataset.color;$('#edColor').value=b.dataset.color;this._refreshAllPreviews();};
    $('#edShapeBtn').onclick=()=>$('#edShapePanel').classList.toggle('hidden');
    $('#edShapeGrid').onclick=e=>{const b=e.target.closest('[data-shape]');if(!b)return;this.draft.marker=b.dataset.shape;$('#edShapePanel').classList.add('hidden');this._refreshShapeBtn();this.syncPreview();};
    $('#edSupply').onchange=e=>{this.draft.attrs.suppliesQi=e.target.checked;this.updateStatus();};
    $('#edRevState').onchange=e=>{this.draft.reverse.centerState=e.target.value;this.syncPreview();this.updateStatus();};
    $('#edPointCombine').onchange=e=>{this.draft.pointCombine=e.target.value;this.syncPreview();this.updateStatus();};
    $('#edRayCombine').onchange=e=>{this.draft.rayGroupCombine=e.target.value;this.syncPreview();this.updateStatus();};
    $('#edCondMode').onchange=e=>{this.draft.conditionMode=e.target.value;this.syncPreview();this.updateStatus();};
    $('#edSize').onchange=e=>this._setBoardSize(+e.target.value);
    $$('.tab[data-editmode]',root).forEach(b=>b.onclick=()=>this.setEditorMode(b.dataset.editmode));
    $('#edAddRay').onclick=()=>{this._addRayCard({});this.syncPreview();this.updateStatus();};
    $('#edSave').onclick=()=>this._save();
    $('#edCancel').onclick=()=>this.onClose&&this.onClose();
    root.addEventListener('change',e=>{
      if(e.target.matches('#edPointRows select,#edControlledRows select,#edRayRows select,#edRayRows input')){this.syncPreview();this.updateStatus();}
    });
    root.addEventListener('input',e=>{
      if(e.target.matches('#edRayRows input[type=number]')){this.syncPreview();this.updateStatus();}
    });
    root.addEventListener('click',e=>{
      const del=e.target.closest('[data-delpoint]');
      if(del){del.closest('.point-row').remove();this.syncPreview();this.updateStatus();return;}
      const delRay=e.target.closest('[data-delray]');
      if(delRay){delRay.closest('.ray-card').remove();this._renumberRays();this.syncPreview();this.updateStatus();return;}
      const addCond=e.target.closest('[data-addcond]');
      if(addCond){this._addCondRow(addCond.closest('.ray-card').querySelector('.cond-list'),{});this.syncPreview();this.updateStatus();return;}
      const delCond=e.target.closest('[data-delcond]');
      if(delCond){delCond.closest('.cond-row').remove();this.syncPreview();this.updateStatus();return;}
    });
    $('#edSize').addEventListener('change',()=>this.board.fit());
  }
  _refreshAllPreviews(){
    this._refreshShapeBtn();
    $$('#edShapeGrid canvas').forEach((cv,i)=>this._paintGlyph(cv,MARKER_SHAPES[i],this.draft.color));
    this.syncPreview();
  }
  _selectedMode(){return $('#edMode').value;}
  _onModeChanged(){
    const mode=this._selectedMode();
    if(mode!=='pointToCenter')this._clearRows($('#edPointRows'));
    if(mode!=='rayToCenter'&&mode!=='centerToRay')this._clearRows($('#edRayRows'));
    if(mode!=='centerToPoint')this._clearRows($('#edControlledRows'));
    if(mode!=='pointToCenter'&&mode!=='centerToPoint'&&this.editorMode==='point')this.editorMode='center';
    this.draft.controlMode=mode;this._applyModeVisibility();this._refreshSeg();this.syncPreview();this.updateStatus();
  }
  _applyModeVisibility(){
    const mode=this._selectedMode();
    $('#edPointGroup').classList.toggle('hidden',mode!=='pointToCenter');
    $('#edRayGroup').classList.toggle('hidden',mode!=='rayToCenter'&&mode!=='centerToRay');
    $('#edCondGroup').classList.toggle('hidden',mode!=='pointToCenter'&&mode!=='rayToCenter');
    $('#edControlledGroup').classList.toggle('hidden',mode!=='centerToPoint');
    $('#edReverseGroup').classList.toggle('hidden',mode!=='centerToPoint'&&mode!=='centerToRay');
    $('#edRayTitle').textContent=mode==='centerToRay'?'中心控制射线：放射线集（受控段）':'射线 → 中心：方向扫描条件';
    $('#edRayHint').textContent=mode==='centerToRay'?'复用射线卡的方向 / 截断 / 计数；找到截断点才控制它之前这一段，丢失失效、移动重算，无截取则整条到盘边 / 山。':'每条射线单独成卡，避免多条件时看混行。';
    $('#edRevHint').textContent=mode==='centerToRay'?'匹配时，各射线截断点之前的受控段一律禁落；不匹配不生效；射线侧不再配结果。':'匹配时按各点结果执行；不匹配时己方子 / 异方子互换，无子始终禁落、任意子始终放行。';
    $('#edRayCombineRow').classList.toggle('hidden',mode!=='rayToCenter');
    const pb=document.querySelector('[data-editmode="point"]');if(pb)pb.disabled=!(mode==='pointToCenter'||mode==='centerToPoint');
  }
  _modeHint(){
    if(this.editorMode==='center')return '设中心：点棋盘任意交叉点，把中心移过去；已有邻域点保持与中心的相对偏移。';
    if(this.editorMode==='point'){
      if(this._selectedMode()==='centerToPoint')return '加点：点棋盘把该点加入「中心控制点集」（默认结果“无子＝禁落”，可在右侧逐点改）；点错就右键移除，再到正确位置点一次。';
      return '加点：点棋盘添加一个点集邻域点（默认条件“必须无子”，可在右侧改）；点错就右键移除，再到正确位置点一次。';
    }
    return '摆子试算：点交叉点循环摆 黑 / 白 / 空，用来看中心能否落子；右键清空该点。';
  }
  _refreshSeg(){
    $$('.tab[data-editmode]',this.root).forEach(b=>b.classList.toggle('active',b.dataset.editmode===this.editorMode));
    $('#edHint').textContent=this._modeHint();
  }
  setEditorMode(mode){
    if(mode==='point'&&!['pointToCenter','centerToPoint'].includes(this._selectedMode())){
      $('#edStatus').textContent='当前玩法模式不能加点集；先切换玩法模式。';this._refreshSeg();return;
    }
    this.editorMode=mode;this.board.ghost={};this.board.draw();this._refreshSeg();
  }
  _setBoardSize(n){
    n=n===49?49:19;if(n===this.boardSize)return;this.boardSize=n;
    const has=this._count($('#edPointRows'))+this._count($('#edControlledRows'))>0;
    this.center=has?{x:clamp(this.center.x,0,n-1),y:clamp(this.center.y,0,n-1)}:{x:(n-1)/2,y:(n-1)/2};
    this.draft.center={...this.center};this.stones=new Array(n*n).fill(0);this.board.setup(buildSquare(n));
    this.board.ghost={};this.syncPreview();this.updateStatus();
  }
  _count(box){return box?box.querySelectorAll('.point-row').length:0;}
  _onBoardClick(id){
    const x=id%this.boardSize,y=Math.floor(id/this.boardSize);
    if(this.editorMode==='center'){
      this.center={x,y};this.draft.center={x,y};this.syncPreview();this.updateStatus();return;
    }
    if(this.editorMode==='point'){
      const mode=this._selectedMode();if(!['pointToCenter','centerToPoint'].includes(mode)){$('#edStatus').textContent='当前玩法模式不能加点集；先切换玩法模式。';return;}
      const dx=x-this.center.x,dy=y-this.center.y;
      if(dx===0&&dy===0){$('#edStatus').textContent='中心点不能同时当邻域点。';return;}
      const rows=mode==='centerToPoint'?$('#edControlledRows'):$('#edPointRows');
      if(this._pointExists(rows,dx,dy)){$('#edStatus').textContent='这个位置已经在点集里了。';return;}
      this._addPointRow(rows,mode==='centerToPoint'?{dx,dy,result:'empty'}:{dx,dy,need:'empty'},mode==='centerToPoint'?'result':'need');
      this.syncPreview();this.updateStatus();return;
    }
    const cur=this.stones[id];this.stones[id]=cur===0?1:cur===1?-1:0;this.syncPreview();this.updateStatus();
  }
  _onBoardRight(id){
    const x=id%this.boardSize,y=Math.floor(id/this.boardSize);
    if(this.editorMode==='point'){
      const rows=this._selectedMode()==='centerToPoint'?$('#edControlledRows'):$('#edPointRows');
      const dx=x-this.center.x,dy=y-this.center.y;
      const row=$$('.point-row',rows).find(r=>+r.dataset.dx===dx&&+r.dataset.dy===dy);
      if(row){row.remove();this.syncPreview();this.updateStatus();}
      return;
    }
    if(this.editorMode==='stone'){this.stones[id]=0;this.syncPreview();this.updateStatus();}
  }
  _onBoardHover(id){this.board.ghost=this.editorMode==='stone'&&id>=0?{color:1,ok:true}:{};this.board.draw();}
  _pointExists(rows,dx,dy){return $$('.point-row',rows).some(r=>+r.dataset.dx===dx&&+r.dataset.dy===dy);}
  _addPointRow(box,data,kind){
    if(!box)return;
    const row=document.createElement('div');row.className='point-row';row.dataset.dx=data.dx||0;row.dataset.dy=data.dy||0;
    const opts=(kind==='result'?NEED_TYPES.map(n=>[n,RESULT_LABELS[n]]):NEED_TYPES.map(n=>[n,NEED_LABELS[n]]))
      .map(([v,l])=>`<option value="${v}">${l}</option>`).join('');
    row.innerHTML=`<span class="num"></span><select>${opts}</select><button class="mini" data-delpoint>✕</button>`;
    row.title='相对中心 ('+row.dataset.dx+', '+row.dataset.dy+')';
    row.querySelector('select').value=kind==='result'?(data.result||'empty'):(data.need||'empty');
    box.appendChild(row);this._renumber();
  }
  _renumber(){
    for(const box of [$('#edPointRows'),$('#edControlledRows')]){
      if(!box)continue;$$('.point-row',box).forEach((r,i)=>{r.querySelector('.num').textContent=String(i+1);});
    }
  }
  _addRayCard(ray){
    const box=$('#edRayRows');if(!box)return;
    ray=normalizeRay(ray);
    const card=document.createElement('div');card.className='ray-card';
    card.innerHTML=`<div class="ray-head"><span class="title">射线</span>
      <select class="dir">${RAY_DIRS.map(d=>`<option value="${d}">${DIR_LABELS[d]}</option>`).join('')}</select>
      <select class="cut">${CUT_TYPES.map(c=>`<option value="${c}">${CUT_LABELS[c]}</option>`).join('')}</select><span class="spacer"></span><button class="mini" data-delray>✕</button></div>
      <div class="cond-row cut-extra"><span class="muted">第</span><input type="number" class="ord" min=1 max=18 value="${ray.cut.ordinal||1}" style="width:58px"><span class="muted">个截取点</span><label class="check"><input type="checkbox" class="inc" ${ray.cut.include?'checked':''}>含截取点</label></div>
      <div class="cond-list col" style="gap:4px"></div>
      <div class="cond-row"><button class="mini" data-addcond>＋ 条件</button><span class="muted">组内条件</span><select class="comb"><option value="OR">任一满足（OR）</option><option value="AND">全部满足（AND）</option></select></div>`;
    card.querySelector('.dir').value=ray.dir;
    card.querySelector('.cut').value=ray.cut.type;
    card.querySelector('.comb').value=ray.conditionCombine;
    const extra=card.querySelector('.cut-extra');extra.style.display=ray.cut.type==='none'?'none':'';
    card.querySelector('.cut').onchange=e=>{extra.style.display=e.target.value==='none'?'none':'';this.syncPreview();this.updateStatus();};
    for(const c of ray.conditions)this._addCondRow(card.querySelector('.cond-list'),c);
    box.appendChild(card);this._renumberRays();
  }
  _renumberRays(){$$('.ray-card .title',$('#edRayRows')).forEach((t,i)=>t.textContent='射线 '+(i+1));}
  _addCondRow(box,cond){
    if(!box)return;
    const row=document.createElement('div');row.className='cond-row';
    row.innerHTML=`<select class="ctype">${CONDITION_TYPES.map(t=>`<option value="${t}">${COND_LABELS[t]}</option>`).join('')}</select>
      <select class="ccmp">${CMP_TYPES.map(c=>`<option value="${c}">${c}</option>`).join('')}</select>
      <input type="number" class="cval" min=0 max=18 value="${cond.value??1}"><button class="mini" data-delcond>✕</button>`;
    row.querySelector('.ctype').value=cond.type||'empty';row.querySelector('.ccmp').value=cond.cmp||'>=';row.querySelector('.cval').value=cond.value??1;
    box.appendChild(row);
  }
  _collectPoints(box,kind){
    return $$('.point-row',box).map(r=>{const o={dx:+r.dataset.dx,dy:+r.dataset.dy};o[kind]=r.querySelector('select').value;return o;});
  }
  _collectRays(){
    return $$('.ray-card',$('#edRayRows')).map(card=>{
      const conditions=$$('.cond-row .ctype',card).map((sel,i)=>{
        const row=sel.closest('.cond-row');
        return {type:sel.value,cmp:row.querySelector('.ccmp').value,value:parseInt(row.querySelector('.cval').value||0,10)};
      });
      return {dir:card.querySelector('.dir').value,cut:{type:card.querySelector('.cut').value,ordinal:parseInt(card.querySelector('.ord').value||1,10),include:card.querySelector('.inc').checked},
        conditions,conditionCombine:card.querySelector('.comb').value};
    });
  }
  currentDraft(){
    const mode=$('#edMode').value;
    const d={id:this.draft.id,name:$('#edName').value.trim(),note:$('#edNote').value.trim(),controlMode:mode,
      center:{x:this.center.x,y:this.center.y},attrs:{permanentForbidden:false,suppliesQi:$('#edSupply').checked,vision:0,spread:1,neighborSurcharge:0},
      points:[],rays:[],pointCombine:$('#edPointCombine').value,rayGroupCombine:$('#edRayCombine').value,
      conditionMode:$('#edCondMode').value,reverse:{enabled:mode==='centerToPoint'||mode==='centerToRay',centerState:$('#edRevState').value},
      color:this.draft.color,marker:this.draft.marker,builtin:false,createdAt:this.draft.createdAt||Date.now()/1000,updatedAt:Date.now()/1000};
    if(mode==='pointToCenter')d.points=this._collectPoints($('#edPointRows'),'need');
    if(mode==='centerToPoint')d.points=this._collectPoints($('#edControlledRows'),'result');
    if(mode==='rayToCenter'||mode==='centerToRay')d.rays=this._collectRays();
    return d;
  }
  _loose(){return normalizeTemplate(this.currentDraft());}
  syncPreview(){
    if(!this.board)return;
    const mode=$('#edMode').value,col=colorOf(this.draft.color),shape=this.draft.marker;
    this.board.centerMarks={};this.board.pointMarks={};this.board.pointLabels={};this.board.arrows=[];
    this.board.centerMarks[idxOf(this.center.x,this.center.y,this.boardSize)]={color:col,color2:this.draft.color2||col,shape};
    let points=[],kind='';
    if(mode==='pointToCenter'){points=this._collectPoints($('#edPointRows'),'need');kind='need';}
    else if(mode==='centerToPoint'){points=this._collectPoints($('#edControlledRows'),'result');kind='result';}
    let shown=0;
    points.forEach((p,i)=>{
      const sx=this.center.x+p.dx,sy=this.center.y+p.dy;
      if(!inBoard(sx,sy,this.boardSize))return;
      shown++;const pc2=kind?this.stateColor(p[kind]):col;const pi=idxOf(sx,sy,this.boardSize);
      this.board.pointMarks[pi]=pc2;this.board.pointLabels[pi]=String(i+1);
    });
    this._renumber();this._renumberRays();
    const board=this.stones.slice();
    if(mode==='rayToCenter'){
      for(const ray of this._collectRays()){
        const dv=DIRS[ray.dir];let k=1;while(inBoard(this.center.x+dv[0]*k,this.center.y+dv[1]*k,this.boardSize))k++;k=Math.max(k-1,1);
        let rc=col,label=this._rayLabel(ray);
        const hasStones=board.some(v=>v!==0);
        if(hasStones){
          const eng=new TerrainEngine([this._loose()],[],this.boardSize);
          const res=eng.evaluateRay(ray,this.center.x,this.center.y,1,board);
          if(res.pass){rc=GREEN;label+=' ✔';}else{rc=RED;label+=' ✘';}
        }
        this.board.arrows.push({x0:this.center.x,y0:-this.center.y,x1:this.center.x+dv[0]*k,y1:-(this.center.y+dv[1]*k),color:rc,dash:true,label});
      }
    }
    if(mode==='centerToRay'){
      const eng=new TerrainEngine([this._loose()],[],this.boardSize);
      for(const ray of this._collectRays()){
        const dv=DIRS[ray.dir];let k=1;while(inBoard(this.center.x+dv[0]*k,this.center.y+dv[1]*k,this.boardSize))k++;k=Math.max(k-1,1);
        let ex=this.center.x+dv[0]*k,ey=this.center.y+dv[1]*k,rc=col,label=this._rayLabel(ray);
        const res=eng.evaluateRay(ray,this.center.x,this.center.y,1,board);
        if(res.cutFound){ex=res.cutX;ey=res.cutY;}
        if(res.pass){rc=GREEN;label+=' ✔ '+res.segment.length+' 格';for(const c of res.segment)this.board.pointMarks[idxOf(c.x,c.y,this.boardSize)]=col;}
        else{rc=RED;label+=' ✘ '+(res.cutMissing?'截断丢失':'条件不满足');}
        this.board.arrows.push({x0:this.center.x,y0:-this.center.y,x1:ex,y1:-ey,color:rc,dash:true,label});
      }
    }
    const info=$('#edInfo');
    if(mode==='rayToCenter'||mode==='centerToRay')info.textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 射线 '+$$('.ray-card',$('#edRayRows')).length+' 条';
    else if(mode==='pointToCenter')info.textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 邻域 '+points.length+' 点'+(points.length>shown?'（'+(points.length-shown)+' 点在当前预览盘外）':'');
    else if(mode==='centerToPoint')info.textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 受控点 '+points.length+' 个'+(points.length>shown?'（'+(points.length-shown)+' 点在当前预览盘外）':'');
    else info.textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 无控制';
    this.board.draw();this._updateTry();
  }
  stateColor(s){return s==='own'?BLUE:s==='enemy'?CLAY:s==='any'?GREEN:'#8c8066';}
  _rayLabel(r){
    const conds=r.conditions||[];if(!conds.length)return '无条件';
    return conds.map(c=>(COND_LABELS[c.type]||'?')+c.cmp+c.value).join(r.conditionCombine==='OR'?' | ':' & ');
  }
  updateStatus(){
    const v=validateTemplate(this.currentDraft());const st=$('#edStatus');
    if(v.ok){st.textContent='✔ 校验通过，可以保存。';st.style.color=GREEN;}
    else{st.textContent='✕ '+v.errors.join('；');st.style.color=RED;}
    this._updateTry();this.syncInfoOnly();
  }
  syncInfoOnly(){
    const mode=$('#edMode').value;if(!$('#edInfo'))return;
    if(mode==='rayToCenter'||mode==='centerToRay')$('#edInfo').textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 射线 '+$$('.ray-card',$('#edRayRows')).length+' 条';
    else if(mode==='pointToCenter')$('#edInfo').textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 邻域 '+this._count($('#edPointRows'))+' 点';
    else if(mode==='centerToPoint')$('#edInfo').textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 受控点 '+this._count($('#edControlledRows'))+' 个';
    else $('#edInfo').textContent='中心 '+coordLabel(this.center.x,this.center.y)+' · 无控制';
  }
  _tryTarget(eng,board){
    const mode=$('#edMode').value;
    if(mode==='centerToRay'){
      for(const r of this._collectRays()){
        const res=eng.evaluateRay(r,this.center.x,this.center.y,1,board);
        if(!res.pass)continue;
        for(const c of res.segment)if(board[idxOf(c.x,c.y,this.boardSize)]===0)return {x:c.x,y:c.y};
      }
      return {...this.center};
    }
    if(mode==='centerToPoint'){
      for(const p of this._collectPoints($('#edControlledRows'),'result')){
        const q={x:this.center.x+p.dx,y:this.center.y+p.dy};
        if(inBoard(q.x,q.y,this.boardSize))return q;
      }
    }
    return {...this.center};
  }
  _updateTry(){
    const el=$('#edTry');if(!el)return;
    const v=validateTemplate(this.currentDraft());if(!v.ok){el.textContent='';return;}
    const t=v.template,inst={uid:'_editor_tmp',templateId:t.id,cx:this.center.x,cy:this.center.y};
    const eng=new TerrainEngine([t],[inst],this.boardSize),board=this.stones.slice();
    const target=this._tryTarget(eng,board),tl=target.x===this.center.x&&target.y===this.center.y?'中心':'落点 '+coordLabel(target.x,target.y);
    if(board[idxOf(target.x,target.y,this.boardSize)]!==0){el.textContent='试算：'+tl+' 上放了试算子。清掉它（再点一次循环，或右键清空）后才能试算准入。';el.style.color=MUTED;return;}
    const adm=eng.evaluateAdmission(target.x,target.y,1,board),cnt=board.filter(v=>v!==0).length;
    if(adm.allowed){el.textContent='试算（黑）：'+tl+' 可落子'+(cnt>0?'　·　盘上试算子 '+cnt:'');el.style.color=GREEN;return;}
    const why=(adm.reasons||[]).map(r=>'「'+r.templateName+'」'+r.message);
    el.textContent='试算（黑）：'+tl+' 禁落 —— '+why.join('；');el.style.color=RED;
  }
  _save(){
    const draft=this.currentDraft(),v=validateTemplate(draft);
    if(!v.ok){$('#edStatus').textContent='校验未通过：'+v.errors.join('；');$('#edStatus').style.color=RED;return;}
    this.onSave&&this.onSave(v.template);
  }
}
