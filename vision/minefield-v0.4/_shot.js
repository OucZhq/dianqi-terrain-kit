/* 生成两张无头截图：n4 与 n8 下同一场景的线索数字对比 */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const dir = __dirname;
const built = path.join(dir, '扫雷视野demo_v0.4.html');
const edge = 'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe';
const html = fs.readFileSync(built, 'utf8');

function harness(mode, outPng) {
  const probe = `
<script>
window.addEventListener('load', function () {
  setTimeout(function () {
    var MG = window.MG, st = MG.APP.state;
    st.board[4][4] = 1;   // 黑 E4
    st.board[3][4] = 2;   // 白 D4 正交邻点
    st.board[3][3] = 2;   // 白 D3 斜角
    st.clues.push({ r: 4, c: 4, player: 1, move: 1 });
    MG.setClueMode('${mode}');
    MG.refresh();
  }, 300);
});
</script>`;
  const h = path.join(dir, '_harness_' + mode + '.html');
  fs.writeFileSync(h, html.replace('</body>', probe + '\n</body>'), 'utf8');
  execFileSync(edge, [
    '--headless=new', '--disable-gpu', '--no-first-run',
    '--virtual-time-budget=1500', '--window-size=1440,900',
    '--screenshot=' + outPng,
    'file:///' + h.replace(/\\/g, '/')
  ], { stdio: 'ignore' });
  fs.unlinkSync(h);
  console.log('shot ' + path.basename(outPng));
}

harness('n4', path.join(dir, 'artifacts', 'v04-02-n4-scenario.png'));
harness('n8', path.join(dir, 'artifacts', 'v04-03-n8-scenario.png'));
