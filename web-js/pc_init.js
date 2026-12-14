/* ===== 点棋 H5 · 启动与全局入口 ===== */
function enterFree(type='triangle',size=6){
  pc.canvas=null;pc.canvasN=0;pc.view='free';
  new FreePage(type,size);
}
function boot(){
  initPcNet();
  resetPcState();
  renderMenu();
  document.addEventListener('keydown',e=>{
    if(e.key==='Escape'){const ov=$('.overlay');if(ov)ov.remove();}
  });
  if(/[#&?]code=/.test(location.hash))handleUrlShare();
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',boot);else boot();
