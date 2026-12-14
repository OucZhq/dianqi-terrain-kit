/* ===== 点棋 H5 · 导入导出 ===== */
const FORMAT_TEMPLATE='terrain.template',FORMAT_TEMPLATE_SET='terrain.template-set',
  FORMAT_SETUP='terrain.setup',FORMAT_GAME='terrain.game',FORMAT_VERSION=1;
function nowStamp(){
  const d=new Date(),p=n=>String(n).padStart(2,'0');
  return d.getFullYear()+p(d.getMonth()+1)+p(d.getDate())+'-'+p(d.getHours())+p(d.getMinutes())+p(d.getSeconds());
}
function exportedAt(){const d=new Date(),p=n=>String(n).padStart(2,'0');return `${d.getFullYear()}-${p(d.getMonth()+1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}:${p(d.getSeconds())}`;}
function downloadJSON(name,payload){
  const blob=new Blob([JSON.stringify(payload,null,2)],{type:'application/json'});
  const a=document.createElement('a');a.href=URL.createObjectURL(blob);a.download=name;
  document.body.appendChild(a);a.click();setTimeout(()=>{URL.revokeObjectURL(a.href);a.remove();},500);
}
function pickJSON(cb){
  const inp=document.createElement('input');inp.type='file';inp.accept='.json,application/json';
  inp.onchange=()=>{const f=inp.files&&inp.files[0];if(!f)return;const r=new FileReader();
    r.onload=()=>{try{const data=JSON.parse(String(r.result));cb(data,f.name);}catch(err){toast('导入失败：不是有效的 JSON 文件。',false);} };
    r.onerror=()=>toast('导入失败：文件读取失败。',false);r.readAsText(f,'utf-8');};
  inp.click();
}
function usedTemplates(templates,instances){
  const ids=new Set(instances.map(i=>i.templateId));
  return templates.filter(t=>!t.builtin&&ids.has(t.id)).map(t=>deepCopy(t));
}
function packInstances(instances){return instances.map(i=>({templateId:i.templateId,cx:i.cx,cy:i.cy}));}
function templatePayload(t){return {format:FORMAT_TEMPLATE,version:FORMAT_VERSION,exportedAt:exportedAt(),template:deepCopy(t)};}
function templateSetPayload(templates){return {format:FORMAT_TEMPLATE_SET,version:FORMAT_VERSION,exportedAt:exportedAt(),templates:templates.filter(t=>!t.builtin).map(t=>deepCopy(t))};}
function setupPayload(n,instances,templates){return {format:FORMAT_SETUP,version:FORMAT_VERSION,exportedAt:exportedAt(),boardSize:n,templates:usedTemplates(templates,instances),instances:packInstances(instances)};}
function gamePayload(game,templates,instances){
  const s=game.snapshot();
  return {format:FORMAT_GAME,version:FORMAT_VERSION,exportedAt:exportedAt(),boardSize:game.n,ruleset:game.ruleset,
    startedAt:game.startedAt||'',endedAt:game.endedAt||'',templates:usedTemplates(templates,instances),instances:packInstances(instances),
    state:{board:s.board,turn:s.turn,caps:{black:s.caps[1]||0,white:s.caps[-1]||0},passes:s.passes,ended:s.ended,
      baseline:s.baseline,baselineHash:s.baselineHash,moveNo:s.moveNo,log:s.log,lastMove:s.lastMove,stats:s.stats,result:s.result}};
}
function detectKind(d){
  if(!d||typeof d!=='object')return '';
  const f=String(d.format||'');
  if(f===FORMAT_TEMPLATE||(d.template&&typeof d.template==='object'))return 'template';
  if(f===FORMAT_TEMPLATE_SET||(Array.isArray(d.templates)&&!d.instances&&!d.state))return 'template_set';
  if(f===FORMAT_SETUP||(Array.isArray(d.instances)&&!d.state))return 'setup';
  if(f===FORMAT_GAME||d.state)return 'game';
  return '';
}
function configFingerprint(t){
  const n=normalizeTemplate(deepCopy(t));delete n.id;delete n.name;delete n.note;delete n.createdAt;delete n.updatedAt;delete n.builtin;
  return JSON.stringify(n);
}
function mergeTemplates(local,incoming,update){
  let templates=deepCopy(local);const idMap={};let added=0,updated=0,reused=0;
  for(const raw of incoming||[]){
    const t=normalizeTemplate(raw);t.builtin=false;
    const same=templates.find(x=>x.id===t.id);
    if(same){
      if(update){Object.assign(same,t);updated++;continue;}
      const newId=uid('tpl_imp');idMap[t.id]=newId;t.id=newId;templates.push(t);added++;continue;
    }
    templates.push(t);added++;
  }
  return {templates,idMap,added,updated,reused};
}
function resolveInstances(instances,templates,idMap,n){
  const ids=new Set(templates.map(t=>t.id));const out=[],used=new Set();const errors=[];
  for(const raw of instances||[]){
    let tid=String(raw.templateId||'');if(idMap&&idMap[tid])tid=idMap[tid];
    if(!ids.has(tid)){errors.push('地形引用了不存在的模板：'+tid);continue;}
    const cx=parseInt(raw.cx,10),cy=parseInt(raw.cy,10);
    if(!inBoard(cx,cy,n)){errors.push('地形中心越界：'+coordLabel(cx,cy));continue;}
    const key=cx+','+cy;if(used.has(key)){errors.push('同一位置出现两个地形中心：'+coordLabel(cx,cy));continue;}
    used.add(key);out.push({uid:String(raw.uid||uid('inst')),templateId:tid,cx,cy});
  }
  return {ok:errors.length===0,errors,instances:out};
}

/* ---------- 落地：文件导入与分享码共用 ---------- */
function applyTemplatePayload(data){
  const parsed=validateTemplate(data.template||data);
  if(!parsed.ok)return {ok:false,error:parsed.errors[0]};
  const t=parsed.template;t.builtin=false;
  const i=pc.templates.findIndex(x=>x.id===t.id);
  if(i>=0&&!pc.templates[i].builtin)pc.templates[i]=t;
  else{t.id=uid('tpl_imp');pc.templates.push(t);}
  pc.selectedId=t.id;renderLibrary();saveAll();
  return {ok:true,name:t.name,replaced:i>=0};
}
function applyTemplateSetPayload(data){
  const incoming=(data.templates||[]).filter(t=>t&&typeof t==='object');
  const m=mergeTemplates(pc.templates,incoming,true);
  pc.templates=m.templates;renderLibrary();saveAll();
  return {ok:true,added:m.added,updated:m.updated};
}
function applySetupPayload(data){
  const n=clamp(parseInt(data.boardSize||13,10),3,49);
  const incoming=(data.templates||[]).filter(t=>t&&typeof t==='object');
  const m=mergeTemplates(pc.templates,incoming,false);
  const r=resolveInstances(data.instances,m.templates,m.idMap,n);
  if(!r.ok)return {ok:false,error:r.errors[0]};
  pc.templates=m.templates;pc.boardSize=n;pc.instances=r.instances;
  if(pc.phase==='play'){pc.phase='setup';pc.game=null;pc.terrain=null;pc.frozenTemplates=[];pc.frozenInstances=[];}
  pc.canvasN=0;showTab('game');refreshGamePage();saveAll();
  return {ok:true,n,count:r.instances.length};
}
function applyGamePayload(data){
  const n=clamp(parseInt(data.boardSize||13,10),3,49);
  const incoming=(data.templates||[]).filter(t=>t&&typeof t==='object');
  const m=mergeTemplates(pc.templates,incoming,false);
  const r=resolveInstances(data.instances,m.templates,m.idMap,n);
  if(!r.ok)return {ok:false,error:r.errors[0]};
  const st=data.state||{};
  if(!Array.isArray(st.board)||st.board.length!==n*n)return {ok:false,error:'盘面数据不完整。'};
  pc.templates=m.templates;pc.boardSize=n;pc.instances=r.instances;
  pc.frozenTemplates=deepCopy(m.templates);pc.frozenInstances=deepCopy(r.instances);
  pc.terrain=new TerrainEngine(pc.frozenTemplates,pc.frozenInstances,n);
  pc.playMode=String(data.ruleset||'go')==='gomoku'?1:0;
  pc.game=new TerrainGame(pc.terrain,n,pc.playMode===1?'gomoku':'go');
  const caps=st.caps||{};const state={board:st.board.slice(),turn:st.turn=== -1?-1:1,caps:{1:caps.black??caps[1]??0,'-1':caps.white??caps[-1]??0},
    passes:st.passes||0,baseline:(st.baseline||[]).slice(),baselineHash:st.baselineHash||'',moveNo:st.moveNo||0,
    log:deepCopy(st.log||[]),lastMove:st.lastMove?{...st.lastMove}:null,stats:deepCopy(st.stats||pc.game.stats),
    ended:!!st.ended,result:st.result||'对局进行中'};
  if(state.baseline.length!==n*n)state.baseline=state.board.slice();
  pc.game.restore(state);pc.phase='play';pc.lanMatch=false;pc.lastAttempt={};pc.koPoints=[];
  pc.canvasN=0;showTab('game');refreshGamePage();saveAll();
  return {ok:true,moveNo:pc.game.moveNo,turn:pc.game.turn};
}

/* ---------- 导出 ---------- */
function exportTemplate(id){
  const t=findTpl(id);if(!t)return;
  downloadJSON('点棋_模板_'+t.name.replace(/[\\/:*?"<>|]/g,'_')+'.json',templatePayload(t));
  toast('已导出模板「'+t.name+'」的 JSON 文件。');
}
function exportTemplateSet(){
  const user=pc.templates.filter(t=>!t.builtin);
  if(!user.length){toast('没有可导出的自建模板。',false);return;}
  downloadJSON('点棋_模板集_'+nowStamp()+'.json',templateSetPayload(pc.templates));
  toast('已导出模板集（'+user.length+' 个自建模板）。');
}
function importTemplateFile(){
  pickJSON((data,name)=>{
    if(detectKind(data)!=='template'){toast('这是'+kindLabel(detectKind(data))+'，请用对应的导入按钮。',false);return;}
    const r=applyTemplatePayload(data);
    if(!r.ok){toast('导入失败：'+r.error,false);return;}
    toast('已导入模板「'+r.name+'」。');
  });
}
function importTemplateSetFile(){
  pickJSON((data,name)=>{
    if(detectKind(data)!=='template_set'){toast('这是'+kindLabel(detectKind(data))+'，请用对应的导入按钮。',false);return;}
    const r=applyTemplateSetPayload(data);
    toast('已导入模板集：新增 '+r.added+' 个，更新 '+r.updated+' 个。');
  });
}
function exportSetup(){
  downloadJSON('点棋_布阵_'+nowStamp()+'.json',setupPayload(pc.boardSize,pc.instances,pc.templates));
  toast('已导出布阵（'+pc.instances.length+' 个地形）。');
}
function importSetupFile(){
  pickJSON(data=>{
    if(detectKind(data)!=='setup'){toast('这是'+kindLabel(detectKind(data))+'，请用「导入布阵」。',false);return;}
    const r=applySetupPayload(data);
    if(!r.ok){toast('导入失败：'+r.error,false);return;}
    toast('已导入布阵：'+r.n+' 路 · '+r.count+' 个地形。');
  });
}
function exportGame(){
  if(!pc.game){toast('当前没有可导出的对局。',false);return;}
  downloadJSON('点棋_实战_'+nowStamp()+'.json',gamePayload(pc.game,pc.frozenTemplates,pc.frozenInstances));
  toast('已导出实战（第 '+pc.game.moveNo+' 手）。');
}
function importGameFile(){
  pickJSON(data=>{
    if(detectKind(data)!=='game'){toast('这是'+kindLabel(detectKind(data))+'，请用「导入实战」。',false);return;}
    const r=applyGamePayload(data);
    if(!r.ok){toast('导入失败：'+r.error,false);return;}
    toast('已导入实战：第 '+r.moveNo+' 手 · '+(r.turn===1?'黑':'白')+'方落子');
  });
}
function kindLabel(k){return {template:'模板',template_set:'模板集',setup:'布阵',game:'实战'}[k]||'未知文件';}
