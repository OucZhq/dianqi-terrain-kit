// H5 分享码 / 反馈 UI 冒烟：需先启动 Edge/Chrome，--remote-debugging-port=9222
// 用法：node _build/test_share_ui.js
const fs=require('fs');
const path=require('path'),{pathToFileURL}=require('url');
const base=pathToFileURL(path.join(__dirname,'..','index.html')).href;
const code=fs.readFileSync(path.join(__dirname,'_share_code.txt'),'utf8').trim();
(async()=>{
  const list=await (await fetch('http://127.0.0.1:9222/json/list')).json();
  let page=list.find(p=>p.type==='page');
  if(!page)page=await (await fetch('http://127.0.0.1:9222/json/new?'+encodeURIComponent(base),{method:'PUT'})).json();
  const ws=new WebSocket(page.webSocketDebuggerUrl);
  let id=0;const pending={};const events=[];
  ws.onmessage=e=>{const m=JSON.parse(e.data);if(m.id&&pending[m.id]){pending[m.id](m);delete pending[m.id];}else events.push(m);};
  await new Promise(r=>ws.onopen=r);
  const send=(method,params={})=>new Promise(res=>{const i=++id;pending[i]=res;ws.send(JSON.stringify({id:i,method,params}));});
  const evalJs=async(expr)=>{
    const r=await send('Runtime.evaluate',{expression:expr,awaitPromise:true,returnByValue:true,userGesture:true});
    if(r.result&&r.result.exceptionDetails){console.log('EXC',JSON.stringify(r.result.exceptionDetails));return null;}
    return r.result&&r.result.result?r.result.result.value:undefined;
  };
  await send('Runtime.enable');await send('Page.enable');await send('Log.enable');
  await send('Emulation.setDeviceMetricsOverride',{width:1600,height:1000,deviceScaleFactor:1,mobile:false});

  // 1) 打开页面，生成分享码，打开弹窗，粘贴导入
  await send('Page.navigate',{url:base});
  await new Promise(r=>setTimeout(r,1500));
  events.length=0;
  const out1=await evalJs(`(async()=>{
    const o={};
    enterTerrain();
    await new Promise(r=>setTimeout(r,50));
    o.shareBtn=!!document.querySelector('#btnShare');
    await openShareModal(setupPayload(13,exampleLayout(),seedTemplates()));
    o.codeLen=(document.querySelector('#shareCode')||{}).value.length;
    o.stat=(document.querySelector('#shareStat')||{}).textContent;
    document.querySelector('[data-close]').click();
    o.importOk=await importShareText(${JSON.stringify(code)});
    o.inst=pc.instances.length;o.n=pc.boardSize;o.phase=pc.phase;
    o.fbBtn=!!document.querySelector('#btnFeedback');
    await openFeedbackModal();
    o.fbModal=!!document.querySelector('#fbBody');
    o.qqNum=document.body.innerText.includes('1138626996');
    o.qqAnswer=document.body.innerText.includes('上三角，上石青下石绿');
    o.qqImg=!!document.querySelector('.qq-group img');
    document.querySelector('#fbBody').closest('.overlay').remove();
    return o;
  })()`);
  console.log('UI:',JSON.stringify(out1));
  const logs=events.filter(e=>e.method==='Runtime.exceptionThrown'||e.method==='Log.entryAdded'||e.method==='Runtime.consoleAPICalled');
  if(logs.length)console.log('LOGS',JSON.stringify(logs.slice(-10),null,1));

  // 2) 直接用 #code= 链接打开
  await evalJs('localStorage.clear()');
  const url2=base+'?from=share#code='+code;
  await send('Page.navigate',{url:url2});
  await new Promise(r=>setTimeout(r,1800));
  const out2=await evalJs(`({inst:pc.instances.length,n:pc.boardSize,phase:pc.phase,hash:location.hash,tab:pc.tab})`);
  console.log('URL:',JSON.stringify(out2));

  const s=await send('Page.captureScreenshot',{format:'png'});
  if(s.result&&s.result.data)fs.writeFileSync(__dirname+'/shot_share.png',Buffer.from(s.result.data,'base64'));
  ws.close();
  const ok=out1&&out1.shareBtn&&out1.codeLen>100&&out1.importOk&&out1.inst===10&&out1.fbModal&&out1.qqNum&&out1.qqAnswer&&out1.qqImg&&out2&&out2.inst===10&&out2.hash==='';
  console.log(ok?'PASS':'FAIL');
  process.exit(ok?0:1);
})().catch(e=>{console.error(e);process.exit(1);});
