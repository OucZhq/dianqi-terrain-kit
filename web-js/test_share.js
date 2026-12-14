// H5 分享码往返测试：node _build/test_share.js
const fs=require('fs'),vm=require('vm'),path=require('path');
const ctx={console,TextEncoder,TextDecoder,btoa,atob,CompressionStream,DecompressionStream,Blob,Response,
  location:{href:'https://example.com/dianqi/'},navigator:{},setTimeout,clearTimeout,URL};
vm.createContext(ctx);
for(const f of ['pc_core.js','pc_io.js','pc_share.js']){
  vm.runInContext(fs.readFileSync(path.join(__dirname,f),'utf8'),ctx,{filename:f});
}
(async()=>{
  const payload=vm.runInContext('setupPayload(13,exampleLayout(),seedTemplates())',ctx);
  const enc=await ctx.shareEncode(payload);
  console.log('setup encode:',enc.ok,enc.kind,enc.chars,'chars','raw',enc.bytes,'comp',enc.compressed);
  const dec=await ctx.shareDecode(enc.code);
  console.log('setup decode:',dec.ok,dec.kind,dec.data&&dec.data.boardSize,dec.data&&dec.data.instances.length,dec.error||'');
  if(!dec.ok||dec.data.boardSize!==13)process.exit(1);

  // 模板
  const tpl=vm.runInContext('seedTemplates()[1]',ctx);
  const tp=vm.runInContext('templatePayload',ctx)(tpl);
  const te=await ctx.shareEncode(tp);
  console.log('template encode:',te.ok,te.chars,'chars');
  const td=await ctx.shareDecode(te.code);
  console.log('template decode:',td.ok,td.data&&td.data.template.name,td.error||'');
  if(!td.ok)process.exit(1);

  // 链接 + 空白 + 坏码
  const messy='看这局：\n  https://example.com/dianqi/#code='+enc.code+'  \n来下';
  const md=await ctx.shareDecode(messy);
  console.log('link decode:',md.ok,md.error||'');
  for(const bad of ['','你好','XX1Sz.eJx','DQ1Sz.eJx','DQ1Sz.!!!!']){
    const r=await ctx.shareDecode(bad);
    console.log('bad rejected:',JSON.stringify(bad).slice(0,14),!r.ok);
    if(r.ok)process.exit(1);
  }
  fs.writeFileSync(path.join(__dirname,'_share_code.txt'),enc.code,'utf8');
  console.log('OK. code written to _build/_share_code.txt');
})().catch(e=>{console.error(e);process.exit(1);});
