/* ===== 点棋 H5 · 特殊形状棋盘 ===== */
class FreePage{
  constructor(type='triangle',size=6){
    pc.view='free';pc.free=this;pc.canvas=null;
    this.type=type==='hex'?'hex':'triangle';
    this.size=this.type==='hex'?clamp(size,1,19):clamp(size,2,28);
    this.ruleset='go';this.waiting=LanNet.isClient();this.endedShown=false;this.msg='';this.gameStarted=false;
    this.geom=buildBoard(this.type,this.size);
    this.game=new BoardGame(this.geom,this.ruleset);
    this.build();this.bind();this.newGame(false);
  }
  build(){
    app().innerHTML=`<div class="app">
      <div class="card topbar"><button id=frMenu>← 菜单</button><div class="sep"></div>
        <div class="h2" id=frTitle>特殊形状棋盘</div><div class="muted" id=frHint>${this.type==='triangle'?'6 邻接 · 2–28 层':'3 邻接 · 1–19 层'}</div>
        <span class="spacer"></span><span class="lan-chip" id=frLanChip></span><button id=frLan>联机</button>
        <div class="sep"></div><button id=frTopPass>虚着</button><button id=frTopUndo>悔棋</button><button class="primary" id=frTopNew>新局</button></div>
      <div class="content"><div class="free-body">
        <div class="board-col"><div class="card board board-panel"><canvas id=frCanvas></canvas>
          <div class="wait-cover hidden" id=frWait><div class="card"><div class="h2">联机中</div><div class="muted">等待房主开局…</div></div></div></div></div>
        <div class="free-side">
          <div class="card"><div class="h3">对局设置</div><div class="col" style="gap:8px;margin-top:8px">
            <div class="field"><span class="muted">玩法</span><select id=frRules><option value=go>围棋</option><option value=gomoku>五子棋</option></select></div>
            <div class="field"><span class="muted">形状</span><select id=frType><option value=triangle>三角形</option><option value=hex>六边形</option></select></div>
            <div class="field"><span class="muted">层数</span><input type=number id=frSize min=2 max=28 value="${this.size}" style="width:72px"><button class="mini" id=frApply>应用</button></div>
            <div class="field"><span class="muted">快捷</span><div class="row" id=frChips style="gap:6px"></div></div>
          </div></div>
          <div class="card"><div class="free-status"><span class="turn-dot" id=frTurnDot></span><div class="free-title" id=frTurn>黑方落子 · 第 0 手</div></div></div>
          <div class="card"><div class="muted" id=frHover>悬停点位查看详情</div></div>
          <div class="card" style="flex:1;min-height:140px;display:flex;flex-direction:column"><div class="h3">棋谱</div><div class="list tall" id=frLog style="max-height:none;flex:1"></div></div>
          <div class="card"><div class="h3">统计</div><div class="stats" id=frStats></div></div>
          <div class="checkrow" style="padding:0 2px"><label class="check"><input type=checkbox id=frLabels>坐标</label><label class="check"><input type=checkbox id=frQi>气数</label><label class="check"><input type=checkbox id=frKo>劫点</label></div>
        </div>
      </div></div>
      <div class="free-toast" id=frToast></div>
    </div>`;
    this.canvas=new BoardCanvas($('#frCanvas'),{labels:false,onClick:id=>this.click(id),onHover:id=>this.hover(id)});
    this.canvas.setup(this.geom);
    pc.canvas=this.canvas;
    this.updateConfig();
  }
  updateConfig(){
    $('#frRules').value=this.ruleset;
    $('#frType').value=this.type;
    $('#frSize').min=this.type==='hex'?1:2;$('#frSize').max=this.type==='hex'?19:28;$('#frSize').value=this.size;
    const chips=this.type==='triangle'?[3,6,12,28]:[2,4,8,19];
    $('#frChips').innerHTML=chips.map(v=>`<button class="mini" data-chip="${v}">${v}</button>`).join('');
    $$('#frChips [data-chip]').forEach(b=>b.onclick=()=>{this.size=+b.dataset.chip;this.rebuild();this.newGame();this.updateConfig();});
    const lock=LanNet.isClient()&&LanNet.linked;
    $('#frRules').disabled=lock;$('#frType').disabled=lock;$('#frSize').disabled=lock;$('#frApply').disabled=lock;
    $$('#frChips button').forEach(b=>b.disabled=lock);
    this.waiting=LanNet.isClient()&&!this.gameStarted;
  }
  bind(){
    $('#frMenu').onclick=()=>{if(LanNet.active)LanNet.leave('已离开特殊形状棋盘');pc.view='menu';pc.free=null;pc.canvas=null;renderMenu();};
    $('#frRules').onchange=e=>{this.ruleset=e.target.value;this.newGame();this.msg=this.ruleset==='gomoku'?'已切换到五子棋：自由落子，不提子、不判劫、不判自杀，胜负人工。':'已切换到围棋：恢复气、提子与劫的判定。';this.sync();};
    $('#frType').onchange=e=>this.switchType(e.target.value);
    $('#frApply').onclick=()=>{
      const min=this.type==='hex'?1:2,max=this.type==='hex'?19:28;
      const v=clamp(parseInt($('#frSize').value||this.size,10),min,max);$('#frSize').value=v;
      if(v===this.size)return;this.size=v;this.rebuild();this.newGame();this.updateConfig();
    };
    $('#frSize').addEventListener('keydown',e=>{if(e.key==='Enter')$('#frApply').click();});
    $('#frLabels').onchange=e=>{this.canvas.opts.labels=e.target.checked;this.canvas.draw();};
    $('#frQi').onchange=e=>{this.canvas.showLibs=e.target.checked;this.sync();};
    $('#frKo').onchange=e=>{this.canvas.showKo=e.target.checked;this.sync();};
    $('#frTopPass').onclick=()=>this.pass();
    $('#frTopUndo').onclick=()=>this.undo();
    $('#frTopNew').onclick=()=>this.newGame(true);
    $('#frLan').onclick=()=>{LanEntry.mode='free';openLanPanel();};
  }
  switchType(type){
    if(type===this.type)return;
    this.type=type==='hex'?'hex':'triangle';this.size=this.type==='hex'?clamp(this.size,1,19):clamp(this.size,2,28);
    this.rebuild();this.newGame();this.updateConfig();
  }
  updateTabs(){}
  rebuild(){
    this.geom=buildBoard(this.type,this.size);this.game=new BoardGame(this.geom,this.ruleset);
    this.canvas.setup(this.geom);this.endedShown=false;
  }
  newGame(notify=true){
    if(LanNet.isClient()&&notify){LanNet.send('free.restart',{});return;}
    this.game=new BoardGame(this.geom,this.ruleset);this.endedShown=false;this.waiting=false;this.gameStarted=true;
    this.msg=this.type==='triangle'?'三角形棋盘：6 邻接，每点最多 6 口气。':'六边形棋盘：3 邻接，每点最多 3 口气。';
    this.sync();
    if(notify&&LanNet.isHost()&&LanNet.linked&&pc.view==='free')this.sendStart();
  }
  sendStart(){
    if(!LanNet.isHost()||!LanNet.linked)return false;
    LanNet.send('free.start',{type:this.type,size:this.size,ruleset:this.ruleset,state:this.game.serialize()});
    return true;
  }
  click(id){
    if(this.waiting){this.msg='等待房主开局…';this.sync();return;}
    if(this.game.ended){this.msg='对局已经结束，点“新局”。';this.sync();return;}
    if(LanNet.isClient()&&LanNet.linked){
      if(this.game.turn!==2){this.msg='还没轮到你落子（你执白）。';this.sync();return;}
      LanNet.send('free.play',{id});return;
    }
    const r=this.game.playAt(id);
    if(r.ok){const lbl=this.geom.points[id]?this.geom.points[id].label:('#'+id);this.msg=(r.move.color===1?'黑':'白')+' '+lbl+' 落子'+(r.captured?'，提 '+r.captured+' 子':'')+'。';}
    else this.msg=this.failure(r.stage);
    this.afterMove();
  }
  failure(stage){return {occupied:'这个点已经有棋子了。',suicide:'禁自杀：落子后己方无气。',ko:'禁回提：盘面与劫基准相同。',out:'落点不在棋盘上。',ended:'对局已经结束。'}[stage]||'落子未通过。';}
  afterMove(){
    this.sync();
    if(LanNet.isHost()&&LanNet.linked)this.pushState();
    if(this.game.ended&&!this.endedShown){this.endedShown=true;setTimeout(()=>this.showEnd(),120);}
  }
  pushState(){if(!LanNet.isHost()||!LanNet.linked)return;LanNet.send('free.state',{state:this.game.serialize(),note:this.msg});}
  pass(){
    if(this.waiting)return;
    if(LanNet.isClient()&&LanNet.linked){LanNet.send('free.pass',{});return;}
    const r=this.game.doPass();if(!r.ok){this.msg=r.msg||'无法虚着。';this.sync();return;}
    this.msg='虚着。轮到'+(this.game.turn===1?'黑':'白')+'方。';
    this.afterMove();
  }
  async undo(){
    if(this.waiting)return;
    if(LanNet.active&&LanNet.linked){
      if(!this.game.ownsLastMove(LanNet.isHost()?1:2)){this.msg='只能悔自己刚下的一手。';this.sync();return;}
      if(LanNet.isClient()){LanNet.send('free.undo',{serial:this.game.moveSerial()});this.msg='已请求悔棋，等房主同意。';this.sync();return;}
      LanNet.send('free.undoRequest',{serial:this.game.moveSerial()});this.msg='已请求悔棋，等对手同意。';this.sync();return;
    }
    const r=this.game.undo();if(!r.ok){this.msg='没有可悔的棋。';this.sync();return;}
    this.msg='已悔棋。';this.afterMove();
  }
  showEnd(){
    const b=this.game.summary();
    const box=modal(`<div class="confirm"><h2>对局结束</h2><p>双虚着终局，未计分</p>
      <div class="stats" style="text-align:left;display:inline-block;margin:4px 0 8px">黑子 ${b.black} · 白子 ${b.white}
提子：黑 ${b.caps[1]} / 白 ${b.caps[2]}
共 ${b.moves} 手</div>
      <div class="row" style="justify-content:center"><button class="primary" data-new>再来一局</button><button data-close>看看棋盘</button></div></div>`,'narrow');
    box.dataset.lock='1';
    box.querySelector('[data-new]').onclick=()=>{box.remove();this.newGame(true);};
    box.querySelector('[data-close]').onclick=()=>box.remove();
  }
  hover(id){
    const el=$('#frHover');if(!el)return;
    if(id<0){el.textContent='悬停点位查看棋团与气';this.canvas.inspectGroup={};this.canvas.draw();return;}
    const p=this.geom.points[id];const lbl=p?p.label:'#'+id;
    if(this.game.board[id]){
      const who=this.game.board[id]===1?'黑':'白';
      if(this.ruleset==='gomoku'){el.textContent=lbl+' · '+who+'子';this.canvas.inspectGroup={};this.canvas.draw();return;}
      const g=this.game.groupAt(id);this.canvas.inspectGroup={stones:g.stones,liberties:g.liberties};
      el.textContent=lbl+' · '+who+'棋团 '+g.stones.length+' 子 · 气 '+g.liberties.length;
    }else{
      const probe=this.game.probe(id);this.canvas.inspectGroup={};
      el.textContent=lbl+' · '+(probe.ok?'空点 · 可落子':this.failure(probe.stage));
    }
    this.canvas.draw();
  }
  sync(){
    const g=this.game,b=this.geom;
    this.canvas.stones=Array.from({length:b.points.length},(_,i)=>{const v=g.board[i];return v===2?-1:v;});
    this.canvas.lastMove=g.lastMove?{x:g.lastMove.x,color:g.lastMove.color===2?-1:g.lastMove.color}:null;
    this.canvas.libCounts={};if(this.ruleset==='go'&&$('#frQi').checked)for(let i=0;i<g.board.length;i++)if(g.board[i])this.canvas.libCounts[i]=g.groupAt(i).liberties.length;
    this.canvas.koPoints={};if(this.ruleset==='go'&&$('#frKo').checked)for(const k of g.findKoPoints())this.canvas.koPoints[k.index]=true;
    this.canvas.showLibs=this.ruleset==='go'&&$('#frQi').checked;this.canvas.showKo=this.ruleset==='go'&&$('#frKo').checked;
    this.canvas.draw();
    const s=g.summary();
    const name=this.type==='triangle'?'三角形':'六边形';
    if($('#frTitle'))$('#frTitle').textContent=name+'纯盘';
    if($('#frHint'))$('#frHint').textContent=(this.type==='triangle'?'6 邻接 · 2–28 层':'3 邻接 · 1–19 层');
    $('#frTurn').textContent=this.waiting?'等待房主开局':(g.ended?'对局结束 · 第 '+s.moves+' 手':(s.turn===1?'黑方落子':'白方落子')+' · 第 '+s.moves+' 手');
    $('#frTurnDot').className='turn-dot'+(g.ended?' none':s.turn===2?' white':'');
    let libSum=0,singles=0,groups=0;
    const seen={};for(let i=0;i<g.board.length;i++){if(!g.board[i]||seen[i])continue;const gr=g.groupAt(i);groups++;libSum+=gr.liberties.length;if(gr.stones.length===1)singles++;for(const st of gr.stones)seen[st]=true;}
    const avg=groups?(libSum/groups).toFixed(2):'0.00';
    const fill=(100*(s.black+s.white)/b.points.length).toFixed(1);
    const result=g.ended?'双虚着终局，未计分':(this.ruleset==='gomoku'?'对局进行中（胜负人工）':'对局进行中');
    const lines=['手数：'+s.moves+'　虚着：'+s.passes,'黑子 / 白子：'+s.black+' / '+s.white,
      '提子（黑/白）：'+(this.ruleset==='go'?s.caps[1]+' / '+s.caps[2]:'0 / 0'),
      '填盘率：'+fill+'%','棋团数：'+groups+' · 单子：'+singles,'平均气：'+avg,'结果：'+result];
    $('#frStats').textContent=lines.join('\n');
    $('#frLog').innerHTML=g.log.map(m=>{
      if(m.type==='pass')return '<div class="li"><span class="muted">·</span><span class="muted">虚着</span></div>';
      const p=b.points[m.x];return `<div class="li"><span class="dot-stone ${m.color===1?'b':'w'}"></span><span>${esc(p?p.label:'#'+m.x)}</span>${m.captured?`<span class="gold">提 ${m.captured}</span>`:''}</div>`;
    }).join('')||'<div class="muted">还没有落子。在棋盘上点第一手，或直接虚着。</div>';
    $('#frToast').textContent=this.msg||'';
    $('#frWait').classList.toggle('hidden',!this.waiting);
    const chip=$('#frLanChip');if(chip){chip.textContent=LanNet.active?'联机 · '+(LanNet.isHost()?(LanNet.linked?'房主（对手已加入）':'房主（等待）'):'客机'):'';}
  }
  onNet(t,data){
    if(t==='free.start'){
      if(data.type&&(data.type!==this.type||data.size!==this.size||data.ruleset!==this.ruleset)){
        this.type=data.type==='hex'?'hex':'triangle';this.size=clamp(data.size||6,1,49);this.ruleset=data.ruleset==='gomoku'?'gomoku':'go';
        this.geom=buildBoard(this.type,this.size);this.canvas.setup(this.geom);
        $('#frSize').value=this.size;$('#frRules').value=this.ruleset;
      }
      this.game=new BoardGame(this.geom,this.ruleset);this.game.applySerialized(data.state||{});this.waiting=false;this.gameStarted=true;this.endedShown=false;this.msg='房主已开局。';this.updateConfig();this.sync();return;
    }
    if(t==='free.state'){this.game.applySerialized(data.state||{});this.msg=data.note||'';this.sync();return;}
    if(t==='free.play'){if(LanNet.isHost()){const r=this.game.playAt(data.id|0);if(!r.ok)this.msg=this.failure(r.stage);else{const p=this.geom.points[data.id|0];this.msg=(r.move.color===1?'黑':'白')+' '+(p?p.label:'#'+data.id)+' 落子'+(r.captured?'，提 '+r.captured+' 子':'')+'。';}this.afterMove();}return;}
    if(t==='free.pass'){if(LanNet.isHost()){this.game.doPass();this.msg='客机虚着。';this.afterMove();}return;}
    if(t==='free.restart'){if(LanNet.isHost()){this.newGame(true);this.msg='房主重新开局。';}return;}
    if(t==='free.undo'){if(LanNet.isHost()){const serial=this.game.moveSerial();if(!this.game.ownsLastMove(2)){LanNet.send('free.undoReject',{reason:'not_yours'});return;}confirmBox('对手请求悔棋','客机想撤销第 '+serial+' 手（白方）。\n是否同意？','同意悔棋','拒绝').then(ok=>{if(!ok){LanNet.send('free.undoReject',{reason:'declined'});return;}if(this.game.moveSerial()!==serial){LanNet.send('free.undoReject',{reason:'changed'});return;}this.game.undo();this.msg='已同意客机悔棋。';this.afterMove();});}return;}
    if(t==='free.undoRequest'){if(LanNet.isClient()){const serial=this.game.moveSerial();if(!this.game.ownsLastMove(1)){LanNet.send('free.undoResponse',{accept:false,reason:'not_yours'});return;}confirmBox('房主请求悔棋','房主想撤销第 '+serial+' 手（黑方）。\n是否同意？','同意悔棋','拒绝').then(ok=>{if(this.game.moveSerial()!==serial){LanNet.send('free.undoResponse',{accept:false,reason:'changed'});return;}LanNet.send('free.undoResponse',{accept:ok,serial});this.msg=ok?'已同意房主悔棋。':'已拒绝房主悔棋。';this.sync();});}return;}
    if(t==='free.undoResponse'){if(LanNet.isHost()){if(!data.accept){this.msg='对方拒绝悔棋。';this.sync();return;}if(this.game.moveSerial()!==data.serial){this.msg='盘面已变化，悔棋请求作废。';this.sync();return;}this.game.undo();this.msg='对方已同意，悔棋一着。';this.afterMove();}return;}
    if(t==='free.undoReject'){this.msg='悔棋请求未通过。';this.sync();return;}
  }
}
