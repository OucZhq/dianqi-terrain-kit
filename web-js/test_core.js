const fs=require('fs');const vm=require('vm');
const code=fs.readFileSync(__dirname+'/pc_core.js','utf8');
vm.runInThisContext(code);
function out(name,v){console.log(name,JSON.stringify(v));}
const s3=buildSquare(3);out('s3.n',s3.n);out('s3.adj0',s3.adj[0].length);out('s3.adj4',s3.adj[4].length);
const t2=buildTriangle(2);out('t2.n',t2.n);out('t2.adj0',t2.adj[0].length);out('t2.labels',t2.adj[0].map(i=>t2.points[i].label));
out('t2.rings',[t2.points.filter(p=>p.ring===1).length,t2.points.filter(p=>p.ring===2).length]);
out('t24.n',buildTriangle(24).n);out('t28.spokes',buildTriangle(28).spokes.length);
for(const R of [1,2,4,12,19]){
  const h=buildHex(R);const rings={};for(const p of h.points)rings[p.ring]=(rings[p.ring]||0)+1;
  out('hex'+R,{n:h.n,rings,guides:h.guides.length,has0A0:!!h.byLabel['0A0'],has12F24:!!h.byLabel['12F24'],sec5:h.points.filter(p=>p.ring===R&&p.sector===5).length});
}
// iron rules
const b5=buildSquare(5),g=new BoardGame(b5);
g.board[b5.byLabel['C2']]=2;for(const c of ['B2','D2','C3'])g.board[b5.byLabel[c]]=1;
const r=g.playAt(b5.byLabel['C1']);
out('capture',{ok:r.ok,cap:r.captured,c2:g.board[b5.byLabel['C2']],caps:g.caps});
