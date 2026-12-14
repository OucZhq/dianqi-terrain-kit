/* ===== 点棋 H5 · 局域网联机（BroadcastChannel 同源多标签页） ===== */
const LanEntry={mode:'terrain',_pending:false,request(mode){this.mode=mode||this.mode;this._pending=true;},consume(){const v=this._pending;this._pending=false;return v;}};
const LanNet={
  active:false,linked:false,port:7777,hostIp:'',status:'未联机',peerId:'',hostId:'',channel:null,
  role:'',mode:'terrain',onChange:null,handler:null,
  id:'peer_'+Math.random().toString(36).slice(2,9),
  isHost(){return this.active&&this.role==='host';},
  isClient(){return this.active&&this.role==='client';},
  hostRoom(port,mode){
    port=clamp(port,1024,65535);
    if(this.active)return {ok:false,error:'已经在联机中，先断开再开房。'};
    try{
      this.channel=new BroadcastChannel('dianqi-lan-'+port);
      this.channel.onmessage=e=>this._onMessage(e.data);
    }catch(e){return {ok:false,error:'浏览器不支持联机通道：'+e.message};}
    this.active=true;this.role='host';this.linked=false;this.port=port;this.mode=mode||'terrain';this.peerId='';this.hostId=this.id;
    this.status='房间已开，端口 '+port+'，等待对手加入…';
    this._emitChange();this._notify('changed');
    return {ok:true};
  },
  joinRoom(ip,port,mode){
    ip=String(ip||'').trim();port=clamp(port,1024,65535);
    if(!ip)return {ok:false,error:'请先填写房主 IP。'};
    if(this.active)return {ok:false,error:'已经在联机中，先断开再加入。'};
    try{this.channel=new BroadcastChannel('dianqi-lan-'+port);this.channel.onmessage=e=>this._onMessage(e.data);}
    catch(e){return {ok:false,error:'浏览器不支持联机通道：'+e.message};}
    this.active=true;this.role='client';this.linked=false;this.port=port;this.hostIp=ip;this.mode=mode||'terrain';this.hostId='';
    this.status='正在连接 '+ip+':'+port+' …';
    this._emitChange();this._notify('changed');
    const tryHello=()=>{if(this.active&&this.role==='client'&&!this.linked)this._post({t:'hello',mode:this.mode});};
    tryHello();[250,600,1000,1600].forEach(ms=>setTimeout(tryHello,ms));
    setTimeout(()=>{if(this.active&&this.role==='client'&&!this.linked){this.status='连接超时：没有找到该端口上的房主。';this._emitChange();this._notify('changed');}},2800);
    return {ok:true};
  },
  leave(msg){
    if(this.channel){try{this._post({t:'bye'});}catch(e){}}
    if(this.channel){try{this.channel.close();}catch(e){}}
    this.channel=null;this.active=false;this.linked=false;this.role='';this.peerId='';this.hostId='';
    this.status=msg||'未联机';
    this._emitChange();this._notify('changed','left');
  },
  send(t,data){
    if(!this.active||!this.linked)return false;
    this._post({t,data:data||{}});return true;
  },
  _post(obj){
    if(!this.channel)return;
    const msg={app:'dianqi',from:this.id,to:this.role==='host'?this.peerId:this.hostId,mode:this.mode,...obj};
    try{this.channel.postMessage(msg);}catch(e){}
  },
  _onMessage(msg){
    if(!msg||msg.app!=='dianqi'||msg.from===this.id)return;
    if(msg.to&&msg.to!==this.id)return;
    if(msg.t==='hello'){
      if(this.role!=='host')return;
      if(this.mode&&msg.mode&&msg.mode!==this.mode){this._post({t:'busy',to:msg.from,reason:'mode'});return;}
      if(this.peerId&&this.peerId!==msg.from){this._post({t:'busy',to:msg.from,reason:'full'});return;}
      this.peerId=msg.from;this.linked=true;
      this.status='对手已加入（127.0.0.1:'+this.port+'）';
      this._post({t:'welcome',to:msg.from,mode:this.mode,port:this.port});
      this._emitChange();this._notify('peer_joined');
      return;
    }
    if(msg.t==='welcome'){
      if(this.role!=='client')return;
      this.hostId=msg.from;this.linked=true;this.status='已连接房主 '+this.hostIp+':'+this.port;
      this._emitChange();this._notify('connected');
      return;
    }
    if(msg.t==='busy'){
      this.status=msg.reason==='full'?'房主房间已满（已有对手加入）。':'房主的玩法与当前入口不一致，请换对应入口。';
      this._emitChange();return;
    }
    if(msg.t==='bye'){
      if(this.role==='host'&&msg.from===this.peerId){
        this.peerId='';this.linked=false;this.status='对手已离开，房间仍在（端口 '+this.port+'），等待重新加入…';
        this._emitChange();this._notify('peer_left');return;
      }
      if(this.role==='client'&&msg.from===this.hostId){
        this.status='房主已断开；请重新加入或自己开房。';this.active=false;this.linked=false;this.role='';this.channel&&this.channel.close();this.channel=null;
        this._emitChange();this._notify('host_left');return;
      }
      return;
    }
    if(msg.to&&msg.to!==this.id)return;
    if(this.handler)this.handler(msg.t,msg.data||{},msg);
  },
  _emitChange(){if(this.onChange)this.onChange();},
  _notify(event,payload){if(this.notify)this.notify(event,payload);},
  clearLocalMatch(){pc.lanMatch=false;pc.myColor=1;pc.peerReady=false;},
  roomBar(){
    if(!this.active)return '';
    const who=this.isHost()?('房主 · 端口 '+this.port):('客机 · 房主 '+this.hostIp+':'+this.port);
    const peer=this.linked?'对手在线':'等对手';
    return '联机房间仍在（'+who+' · '+peer+'）· 进任意对局页继续，或在联机面板里「断开联机」';
  }
};
window.addEventListener('beforeunload',()=>{if(LanNet.active&&LanNet.channel){try{LanNet._post({t:'bye'});}catch(e){}}});

/* 地形 / 特殊棋盘的联机消息处理 */
function initPcNet(){
  LanNet.notify=(event,payload)=>{
    if(event==='changed'){updateLanChip();if(!LanNet.active&&pc.lanMatch){pc.lanMatch=false;pc.myColor=1;pc.phase='setup';pc.message='联机已断开，回到本地双人对局。';refreshGamePage();renderGameMsg();}}
    if(event==='peer_joined'){
      pc.peerReady=true;updateLanChip();toast('对手已连上，可以开始对局。');
      if(pc.view==='free'&&pc.free&&LanNet.isHost())pc.free.sendStart();
      else if(pc.phase==='wait'){pc.phase='setup';refreshGamePage();}
    }
    if(event==='connected'){
      pc.peerReady=true;updateLanChip();
      if(pc.view==='free'&&pc.free){pc.free.waiting=true;pc.free.updateConfig();pc.free.sync();}
      else if(pc.view==='terrain'&&pc.phase!=='play'){pc.phase='wait';refreshGamePage();}
      toast('已连接房主，等待房主开局…');
    }
    if(event==='peer_left'){
      pc.lanMatch=false;pc.myColor=1;pc.peerReady=false;updateLanChip();
      if(pc.phase==='play'){pc.phase='setup';pc.message='对手已离开，联机对局结束。';refreshGamePage();renderGameMsg();}
      toast('对手已离开联机房间。',false);
    }
    if(event==='host_left'){
      pc.lanMatch=false;pc.myColor=1;pc.peerReady=false;pc.phase='setup';updateLanChip();
      pc.message='房主已断开，回到本地布阵。';refreshGamePage();renderGameMsg();
      toast('房主已断开。',false);
    }
  };
  LanNet.handler=(t,data,msg)=>{
    if(pc.view==='free'&&pc.free){pc.free.onNet(t,data,msg);return;}
    if(t==='terrain.start'){
      applyLanStart(data);return;
    }
    if(t==='terrain.state'){
      applyRemoteGame(data);return;
    }
    if(t==='terrain.play'){
      if(!pc.game||!pc.lanMatch||!LanNet.isHost())return;
      doPlay(data.x|0,data.y|0);return;
    }
    if(t==='terrain.pass'){
      if(!pc.game||!pc.lanMatch||!LanNet.isHost())return;
      doPass();return;
    }
    if(t==='terrain.restart'){
      if(!pc.lanMatch||!LanNet.isHost())return;
      doRestart();return;
    }
    if(t==='terrain.undo'){
      if(!pc.game||!pc.lanMatch||!LanNet.isHost())return;
      if(!pc.game.ownsLastMove(-1)){LanNet.send('terrain.undoReject',{reason:'not_yours'});return;}
      if(pc.game.moveSerial()!==data.serial){LanNet.send('terrain.undoReject',{reason:'changed'});return;}
      const serial=pc.game.moveSerial();
      confirmBox('对手请求悔棋','客机想撤销第 '+serial+' 手（白方 · '+(pc.game.lastMoveType()==='pass'?'虚着':'落子')+'）。\n是否同意？','同意悔棋','拒绝').then(ok=>{
        if(!ok){LanNet.send('terrain.undoReject',{reason:'declined'});pc.message='已拒绝对方的悔棋请求。';renderGameMsg();return;}
        if(!pc.game||pc.game.moveSerial()!==serial){LanNet.send('terrain.undoReject',{reason:'changed'});return;}
        doUndo('已同意对方悔棋。');LanNet.send('terrain.undoDone',{});
      });
      return;
    }
    if(t==='terrain.undoRequest'){
      if(!pc.game||!pc.lanMatch||!LanNet.isClient())return;
      if(!pc.game.ownsLastMove(1)){LanNet.send('terrain.undoResponse',{accept:false,reason:'not_yours'});return;}
      const serial=pc.game.moveSerial();
      confirmBox('房主请求悔棋','房主想撤销第 '+serial+' 手（黑方 · '+(pc.game.lastMoveType()==='pass'?'虚着':'落子')+'）。\n是否同意？','同意悔棋','拒绝').then(ok=>{
        if(!pc.game||pc.game.moveSerial()!==serial){LanNet.send('terrain.undoResponse',{accept:false,reason:'changed'});return;}
        LanNet.send('terrain.undoResponse',{accept:ok,reason:ok?'':'declined',serial});
        pc.message=ok?'已同意，等房主回退。':'已拒绝对方的悔棋请求。';renderGameMsg();
      });
      return;
    }
    if(t==='terrain.undoResponse'){
      if(!pc.lanMatch||!LanNet.isHost())return;
      if(!data.accept){pc.message=data.reason==='not_yours'?'只能悔自己刚下的一手。':'对方拒绝悔棋。';renderGameMsg();return;}
      if(!pc.game||pc.game.moveSerial()!==data.serial){pc.message='盘面已变化，悔棋请求作废。';renderGameMsg();return;}
      doUndo('对方已同意，已悔一着。');return;
    }
    if(t==='terrain.undoReject'){
      pc.message=data.reason==='declined'?'房主拒绝悔棋。':data.reason==='not_yours'?'只能悔自己刚下的一手。':data.reason==='changed'?'盘面已变化，悔棋请求作废。':'暂时无法悔棋，请稍后再试。';
      renderGameMsg();return;
    }
    if(t==='terrain.stop'){
      pc.lanMatch=false;pc.myColor=1;pc.phase='setup';pc.game=null;pc.terrain=null;
      pc.message='房主已结束这一局，回到布阵。';refreshGamePage();renderGameMsg();return;
    }
  };
}
function applyLanStart(data){
  if(!data||!data.state)return;
  pc.templates=deepCopy(data.templates||pc.templates);
  pc.frozenTemplates=deepCopy(data.templates||pc.templates);
  pc.frozenInstances=deepCopy(data.instances||[]);
  pc.instances=deepCopy(pc.frozenInstances);
  pc.boardSize=data.n||13;pc.playMode=data.ruleset==='gomoku'?1:0;
  pc.terrain=new TerrainEngine(pc.frozenTemplates,pc.frozenInstances,pc.boardSize);
  pc.game=new TerrainGame(pc.terrain,pc.boardSize,data.ruleset||'go');
  pc.game.restore(data.state);pc.phase='play';pc.lanMatch=true;pc.myColor=-1;pc.peerReady=true;
  pc.lastAttempt={};pc.koPoints=[];pc.canvasN=0;
  refreshGamePage();pc.message='房主已开局，你执白。';renderGameMsg();updateLanChip();
}
