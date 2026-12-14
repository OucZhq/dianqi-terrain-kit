/* ===== 点棋 H5 · 分享码 =====
 * 与 Godot 端 ShareCode 完全同格式：
 *   DQ1 + 类型 (T/L/S/G) + 方式 (z=deflate / p=原文) + "." + base64url
 * 载荷与 JSON 导出相同，只是去掉默认字段、盘面压成 0/1/2 字符串。
 */
const SHARE_PREFIX='DQ1', SHARE_SEP='.';
const SHARE_KIND_CHARS={template:'T',template_set:'L',setup:'S',game:'G'};
const SHARE_CHAR_KINDS={T:'template',L:'template_set',S:'setup',G:'game'};
const SHARE_COMFORT_LENGTH=3000;
const APP_VERSION='1.0.0';
const FEEDBACK_FORM_URL='';
const QQ_GROUP_NUMBER='1138626996';
const QQ_GROUP_ANSWER='上三角，上石青下石绿';
const QQ_GROUP_QR='__QQ_QR_DATA__';

function shareSlimTemplate(t,keepNote=false){
  const c=deepCopy(t);
  delete c.builtin;delete c.createdAt;delete c.updatedAt;
  if(c.attrs){
    const a=c.attrs;
    if(!a.permanentForbidden&&a.suppliesQi!==false&&(a.vision||0)===0&&(a.spread??1)===1&&(a.neighborSurcharge||0)===0)delete c.attrs;
  }
  if(c.reverse&&!c.reverse.enabled&&(c.reverse.centerState||'none')==='none')delete c.reverse;
  if((c.pointCombine||'OR')==='OR')delete c.pointCombine;
  if((c.rayGroupCombine||'OR')==='OR')delete c.rayGroupCombine;
  if((c.conditionMode||'allow')==='allow')delete c.conditionMode;
  if((c.color2||c.color)===c.color)delete c.color2;
  if(!keepNote||!c.note)delete c.note;
  const rev=c.controlMode==='centerToPoint';
  if(Array.isArray(c.points)){
    c.points=c.points.map(p=>{
      const q={...p};
      if(rev){if((q.result||'own')==='own')delete q.result;}
      else{if((q.need||'empty')==='empty')delete q.need;}
      return q;
    });
    if(!c.points.length)delete c.points;
  }
  if(Array.isArray(c.rays)){
    c.rays=c.rays.map(r=>{
      const q={...r};
      if(q.cut&&(q.cut.type||'none')==='none'&&(q.cut.ordinal??1)===1&&!q.cut.include)delete q.cut;
      if(Array.isArray(q.conditions)&&!q.conditions.length)delete q.conditions;
      if((q.conditionCombine||'OR')==='OR')delete q.conditionCombine;
      return q;
    });
    if(!c.rays.length)delete c.rays;
  }
  return c;
}
function packBoard(arr){
  let s='';
  for(const v of arr)s+=v=== -1?'2':(v===1?'1':'0');
  return s;
}
function unpackBoard(str){
  const out=[];
  for(const ch of str)out.push(ch==='2'?-1:(ch==='1'?1:0));
  return out;
}
function shareSlim(payload){
  const p=deepCopy(payload);delete p.exportedAt;
  const kind=detectKind(p);
  if(kind==='template')p.template=shareSlimTemplate(p.template||{},true);
  else if(kind==='template_set')p.templates=(p.templates||[]).filter(t=>t&&typeof t==='object').map(t=>shareSlimTemplate(t,false));
  else if(kind==='setup'||kind==='game')p.templates=(p.templates||[]).filter(t=>t&&typeof t==='object').map(t=>shareSlimTemplate(t,false));
  const st=p.state;
  if(st&&typeof st==='object'){
    delete st.stats;
    if(!st.lastMove||typeof st.lastMove!=='object')delete st.lastMove;
    if(Array.isArray(st.board)){st.boardStr=packBoard(st.board);delete st.board;}
    if(Array.isArray(st.baseline)){st.baselineStr=packBoard(st.baseline);delete st.baseline;}
  }
  return p;
}
function shareExpand(payload){
  const st=payload&&payload.state;
  if(!st||typeof st!=='object')return;
  if(!Array.isArray(st.board)&&typeof st.boardStr==='string')st.board=unpackBoard(st.boardStr);
  if(!Array.isArray(st.baseline)&&typeof st.baselineStr==='string')st.baseline=unpackBoard(st.baselineStr);
  delete st.boardStr;delete st.baselineStr;
}
function b64urlEncode(bytes){
  let bin='';
  const chunk=0x8000;
  for(let i=0;i<bytes.length;i+=chunk)bin+=String.fromCharCode.apply(null,bytes.subarray(i,i+chunk));
  return btoa(bin).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
}
function b64urlDecode(str){
  if(/[^A-Za-z0-9_-]/.test(str))return null;
  let s=str.replace(/-/g,'+').replace(/_/g,'/');
  while(s.length%4)s+='=';
  try{
    const bin=atob(s),out=new Uint8Array(bin.length);
    for(let i=0;i<bin.length;i++)out[i]=bin.charCodeAt(i);
    return out;
  }catch(e){return null;}
}
async function shareDeflate(bytes){
  if(typeof CompressionStream==='undefined')return null;
  try{
    const stream=new Blob([bytes]).stream().pipeThrough(new CompressionStream('deflate'));
    return new Uint8Array(await new Response(stream).arrayBuffer());
  }catch(e){return null;}
}
async function shareInflate(bytes){
  if(typeof DecompressionStream==='undefined')return null;
  try{
    const stream=new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'));
    return new Uint8Array(await new Response(stream).arrayBuffer());
  }catch(e){return null;}
}
async function shareEncode(payload){
  const kind=detectKind(payload);
  if(!kind||!SHARE_KIND_CHARS[kind])return {ok:false,error:'这份内容缺少类型标记，无法生成分享码。'};
  const raw=new TextEncoder().encode(JSON.stringify(shareSlim(payload)));
  let body=raw,method='p';
  const z=await shareDeflate(raw);
  if(z&&z.length+8<raw.length){body=z;method='z';}
  const code=SHARE_PREFIX+SHARE_KIND_CHARS[kind]+method+SHARE_SEP+b64urlEncode(body);
  return {ok:true,code,kind,chars:code.length,bytes:raw.length,compressed:body.length};
}
function shareExtract(text){
  let s=String(text||'').trim();
  if(!s)return '';
  for(const key of ['#code=','?code=','&code=']){
    const at=s.indexOf(key);
    if(at>=0){s=s.slice(at+key.length);break;}
  }
  s=s.replace(/[\s"']+/g,'');
  const at=s.toUpperCase().indexOf(SHARE_PREFIX);
  if(at<0)return '';
  s=s.slice(at);
  let out='';
  for(const ch of s){
    if(/[A-Za-z0-9_-]/.test(ch)||ch===SHARE_SEP)out+=ch;
    else if(out)break;
  }
  return out;
}
async function shareDecode(text){
  const code=shareExtract(text);
  if(!code)return {ok:false,error:'没有找到分享码。'};
  if(code.slice(0,3).toUpperCase()!==SHARE_PREFIX)return {ok:false,error:'这不是点棋分享码（应以 DQ1 开头）。'};
  if(code.length<7)return {ok:false,error:'分享码不完整，可能复制时少了一段。'};
  const kindChar=code[3].toUpperCase(),method=code[4];
  const kind=SHARE_CHAR_KINDS[kindChar];
  if(!kind)return {ok:false,error:'分享码类型无法识别（'+kindChar+'）。'};
  if(method!=='z'&&method!=='p')return {ok:false,error:'分享码的压缩方式无法识别（'+method+'）。'};
  if(code[5]!==SHARE_SEP)return {ok:false,error:'分享码格式不正确，缺少分隔符。'};
  const body=code.slice(6).trim();
  if(!body)return {ok:false,error:'分享码内容为空。'};
  const bytes=b64urlDecode(body);
  if(!bytes)return {ok:false,error:'分享码里的字符不完整，可能复制时断了。'};
  let raw=bytes;
  if(method==='z'){
    if(typeof DecompressionStream==='undefined')return {ok:false,error:'当前浏览器不支持解压分享码，请换 Chrome / Edge 或桌面版打开。'};
    if(bytes.length<8||bytes[0]!==0x78)return {ok:false,error:'分享码的压缩数据不完整，可能复制时少了一段。'};
    raw=await shareInflate(bytes);
    if(!raw)return {ok:false,error:'分享码解压失败，可能复制时少了一段。'};
  }
  let data;
  try{data=JSON.parse(new TextDecoder().decode(raw));}catch(e){return {ok:false,error:'分享码内容已损坏，无法还原。'};}
  if(!data||typeof data!=='object')return {ok:false,error:'分享码内容已损坏，无法还原。'};
  shareExpand(data);
  const actual=detectKind(data);
  if(!actual)return {ok:false,error:'分享码里缺少类型标记。'};
  if(actual!==kind)return {ok:false,error:'分享码类型不一致（标记为'+kind+'，内容却是'+actual+'）。'};
  return {ok:true,data,kind,chars:code.length};
}

/* ---------- 分享 / 导入弹窗 ---------- */
function shareKindLabel(k){return {template:'模板',template_set:'模板集',setup:'布阵',game:'实战'}[k]||'内容';}
function shareSummary(kind,payload){
  if(kind==='setup')return '布阵 · '+payload.boardSize+'×'+payload.boardSize+' · '+(payload.instances||[]).length+' 个地形';
  if(kind==='game')return '实战 · 第 '+((payload.state||{}).moveNo||0)+' 手 · '+payload.boardSize+'×'+payload.boardSize;
  if(kind==='template')return '模板「'+((payload.template||{}).name||'')+'」';
  if(kind==='template_set')return '模板集 · '+(payload.templates||[]).length+' 个模板';
  return '分享码';
}
async function openShareModal(payload){
  let enc;
  try{enc=await shareEncode(payload);}catch(e){enc={ok:false,error:String(e)};}
  if(!enc.ok){toast('生成分享码失败：'+enc.error,false);return;}
  const link=location.href.split('#')[0]+'#code='+enc.code;
  const box=modal(`<h2>分享${shareKindLabel(enc.kind)}</h2>
    <p class="tip">把分享码发给对方，让对方点顶栏「分享码」粘贴导入；网页版也可以直接发链接，对方打开就能还原。</p>
    <textarea id=shareCode readonly></textarea>
    <div class="foot"><span class="status" id=shareStat></span><span class="spacer"></span>
      <button class="primary" data-copy>复制分享码</button><button data-link>复制链接</button><button data-close>关闭</button></div>
    <div class="sep"></div>
    <h2 style="font-size:16px">也可以直接粘贴别人的码</h2>
    <textarea id=sharePaste placeholder="DQ1S… / DQ1G… / DQ1T… / DQ1L…" style="min-height:64px"></textarea>
    <div class="foot"><span class="spacer"></span><button data-import>导入这段码</button><button data-close2>取消</button></div>`);
  const ta=box.querySelector('#shareCode');ta.value=enc.code;
  box.querySelector('#shareStat').textContent=shareSummary(enc.kind,payload)+' · '+enc.chars+' 字符'+(enc.chars>SHARE_COMFORT_LENGTH?'（偏长，聊天软件可能截断）':'');
  const copy=async(text,msg)=>{try{await navigator.clipboard.writeText(text);toast(msg);}catch(e){ta.focus();ta.select();toast('浏览器不允许自动复制，已选中，按 Ctrl+C。',false);}};
  box.querySelector('[data-copy]').onclick=()=>copy(enc.code,'分享码已复制。');
  box.querySelector('[data-link]').onclick=()=>copy(link,'分享链接已复制，对方打开就能还原。');
  box.querySelector('[data-close]').onclick=()=>box.remove();
  box.querySelector('[data-close2]').onclick=()=>box.remove();
  box.querySelector('[data-import]').onclick=async()=>{
    const ok=await importShareText(box.querySelector('#sharePaste').value);
    if(ok)box.remove();
  };
}
function openImportShareModal(){
  const box=modal(`<h2>粘贴分享码</h2>
    <p class="tip">支持单个模板 / 模板集 / 布阵 / 实战。带 #code= 的链接也能直接粘。</p>
    <textarea id=sharePaste placeholder="DQ1S… / DQ1G… / DQ1T… / DQ1L…" style="min-height:110px"></textarea>
    <div class="foot"><span class="spacer"></span><button class="primary" data-import>导入</button><button data-close>取消</button></div>`);
  box.querySelector('[data-close]').onclick=()=>box.remove();
  box.querySelector('[data-import]').onclick=async()=>{
    const ok=await importShareText(box.querySelector('#sharePaste').value);
    if(ok)box.remove();
  };
}
async function importShareText(text){
  const dec=await shareDecode(text);
  if(!dec.ok){toast('导入失败：'+dec.error,false);return false;}
  if((dec.kind==='setup'||dec.kind==='game')&&pc.lanMatch){
    toast('联机对局中不能导入，先断开联机。',false);return false;
  }
  if((dec.kind==='setup'||dec.kind==='game')&&pc.phase==='play'&&pc.game&&pc.game.moveNo>0){
    const ok=await confirmBox('覆盖当前对局？','当前对局已走到第 '+pc.game.moveNo+' 手，导入会结束这一局。继续？','继续导入');
    if(!ok)return false;
  }
  const r=dec.kind==='template'?applyTemplatePayload(dec.data)
    :dec.kind==='template_set'?applyTemplateSetPayload(dec.data)
    :dec.kind==='setup'?applySetupPayload(dec.data)
    :applyGamePayload(dec.data);
  return !!(r&&r.ok);
}
async function handleUrlShare(){
  const m=location.hash.match(/[#&?]code=([^&]+)/);
  if(!m)return false;
  enterTerrain();
  const ok=await importShareText(decodeURIComponent(m[1]));
  if(ok){
    try{history.replaceState(null,'',location.pathname+location.search);}
    catch(e){location.hash='';}
    toast('已按分享链接还原，可以直接接着下。');
  }
  return ok;
}

/* ---------- 反馈 ---------- */
function feedbackText(body,attachCode,code){
  const lines=['【点棋反馈】','版本：'+APP_VERSION,'平台：Web','场景：'+ (pc.view==='terrain'?'地形对局':'主菜单'),'时间：'+exportedAt(),'','内容：',body.trim()||'（还没有填写）'];
  if(attachCode&&code){lines.push('','当前局面分享码（粘贴到游戏里可原样还原）：',code);}
  return lines.join('\n');
}
async function openFeedbackModal(){
  let code='';
  if(pc.view==='terrain'){
    const payload=pc.phase==='play'&&pc.game?gamePayload(pc.game,pc.frozenTemplates,pc.frozenInstances)
      :(pc.instances.length?setupPayload(pc.boardSize,pc.instances,pc.templates):null);
    if(payload){const enc=await shareEncode(payload);if(enc.ok)code=enc.code;}
  }
  const box=modal(`<h2>反馈 / 建议</h2>
    <p class="tip">不用注册。写下你卡住的那一步，复制后直接发给开发者；带上局面分享码，我能把这盘棋原样摆出来。</p>
    <textarea id=fbBody placeholder="例：第 3 分钟不知道下一步该点哪；「马」这个地形没看懂；……" style="min-height:100px"></textarea>
    <div class="foot"><label class="check"><input type=checkbox id=fbCode ${code?'checked':''} ${code?'':'disabled'}>附带当前局面分享码</label><span class="spacer"></span><span class="status" id=fbStat></span></div>
    <div class="foot"><span class="spacer"></span><button class="primary" data-copy>复制反馈内容</button>${FEEDBACK_FORM_URL?'<button data-form>打开反馈表单</button>':''}<button data-close>关闭</button></div>
    <div class="sep"></div>
    <div class="qq-group">
      <div class="qq-info">
        <div class="h3">QQ 反馈群</div>
        <div class="qq-num">群号 ${QQ_GROUP_NUMBER}</div>
        <p class="tip">加群后把复制的内容贴进群里；带分享码的话，我能把这盘棋原样摆出来。</p>
        <button class="qq-answer" data-copy-answer>入群答案：${QQ_GROUP_ANSWER}（点击复制）</button>
        <button class="mini" data-copy-group>复制群号</button>
      </div>
      ${QQ_GROUP_QR&&!QQ_GROUP_QR.startsWith('__')?`<img src="${QQ_GROUP_QR}" alt="点棋反馈群二维码">`:''}
    </div>`);
  box.querySelector('[data-close]').onclick=()=>box.remove();
  if(FEEDBACK_FORM_URL)box.querySelector('[data-form]').onclick=()=>window.open(FEEDBACK_FORM_URL,'_blank');
  box.querySelector('[data-copy-answer]').onclick=async()=>{
    try{await navigator.clipboard.writeText(QQ_GROUP_ANSWER);box.querySelector('#fbStat').textContent='入群答案已复制';}
    catch(e){toast('浏览器不允许自动复制，请手动选中答案。',false);}
  };
  box.querySelector('[data-copy-group]').onclick=async()=>{
    try{await navigator.clipboard.writeText(QQ_GROUP_NUMBER);box.querySelector('#fbStat').textContent='群号已复制';}
    catch(e){toast('浏览器不允许自动复制，请手动记下群号。',false);}
  };
  box.querySelector('[data-copy]').onclick=async()=>{
    const text=feedbackText(box.querySelector('#fbBody').value,box.querySelector('#fbCode').checked&&code,code);
    try{await navigator.clipboard.writeText(text);box.querySelector('#fbStat').textContent='已复制，进群后直接粘贴';toast('反馈内容已复制。');}
    catch(e){toast('浏览器不允许自动复制，请手动选中复制。',false);}
  };
}
