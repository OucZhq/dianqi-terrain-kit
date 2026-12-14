/* ===== 无头校验：生成注入 harness 的 HTML，调 Edge headless 取回 DOM 并断言 ===== */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const dir = __dirname;
const built = path.join(dir, '扫雷视野demo_v0.4.html');
const harness = path.join(dir, '_headless_harness.html');
const edge = 'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe';

const html = fs.readFileSync(built, 'utf8');

const probe = `
<pre id="headlessResult"></pre>
<script>
window.addEventListener('load', function () {
  setTimeout(function () {
    try {
      var MG = window.MG;
      var report = { errors: [] };

      // 1. 浏览器内自检
      var tests = MG.runTests();
      report.testsTotal = tests.length;
      report.testsPass = tests.filter(function (t) { return t.ok; }).length;
      report.testsFail = tests.filter(function (t) { return !t.ok; }).map(function (t) { return t.name + ' — ' + t.msg; });

      // 2. 默认口径与按钮态
      report.defaultMode = MG.CFG.clueMode;
      report.btnN4active = document.getElementById('modeN4').classList.contains('active');
      report.btnN8active = document.getElementById('modeN8').classList.contains('active');

      // 3. 斜角场景：黑 E4，白 D3（斜角）
      var st = MG.createState({ startStones: false });
      MG.CFG.clueMode = 'n4';
      st.board[4][4] = 1;
      st.board[3][3] = 2;
      st.clues.push({ r: 4, c: 4, player: 1, move: 1 });
      report.n4Diagonal = MG.clueOf(st, 4, 4).number;
      MG.CFG.clueMode = 'n8';
      report.n8Diagonal = MG.clueOf(st, 4, 4).number;

      // 4. UI 开关分发（走真实按钮处理函数）；先把口径与 DOM 复位到 n4，避免探针直改 CFG 造成提前 return
      MG.CFG.clueMode = 'n4';
      MG.APP.state.clueMode = 'n4';
      var entriesBefore = MG.APP.state.log.filter(function (e) { return e.type === 'mode'; }).length;
      MG.setClueMode('n8');
      report.afterToggleMode = MG.CFG.clueMode;
      report.btnN8activeAfter = document.getElementById('modeN8').classList.contains('active');
      report.hintAfterN8 = document.getElementById('boardHint').innerText;
      MG.setClueMode('n4');
      report.afterToggleBack = MG.CFG.clueMode;
      report.btnN4activeAfter = document.getElementById('modeN4').classList.contains('active');
      report.hintAfterN4 = document.getElementById('boardHint').innerText;

      // 5. 对局记录里留下切换条目
      var entriesAfter = MG.APP.state.log.filter(function (e) { return e.type === 'mode'; }).length;
      report.modeLogEntries = entriesAfter - entriesBefore;

      document.getElementById('headlessResult').textContent = 'RESULT:' + JSON.stringify(report);
      document.title = 'HEADLESS_DONE';
    } catch (e) {
      document.getElementById('headlessResult').textContent = 'RESULT:ERROR ' + (e && e.stack ? e.stack : String(e));
      document.title = 'HEADLESS_ERROR';
    }
  }, 300);
});
</script>
`;

const out = html.replace('</body>', probe + '\n</body>');
fs.writeFileSync(harness, out, 'utf8');

const args = [
  '--headless=new',
  '--disable-gpu',
  '--no-first-run',
  '--no-default-browser-check',
  '--virtual-time-budget=2000',
  '--dump-dom',
  'file:///' + harness.replace(/\\/g, '/')
];

let dom = '';
try {
  dom = execFileSync(edge, args, { encoding: 'utf8', timeout: 30000 });
} catch (e) {
  console.error('Edge headless 调用失败：' + (e.message || e));
  process.exit(2);
}

const m = dom.match(/RESULT:([^\n<]+)/);
if (!m) {
  console.error('未在 DOM 中找到校验结果。DOM 片段：\n' + dom.slice(0, 800));
  process.exit(2);
}

let report;
try {
  report = JSON.parse(m[1]);
} catch (e) {
  console.error('结果解析失败：' + m[1]);
  process.exit(2);
}

console.log(JSON.stringify(report, null, 2));

const checks = [
  ['自检全部通过', report.testsFail.length === 0 && report.testsPass === report.testsTotal],
  ['默认口径为 n4', report.defaultMode === 'n4'],
  ['默认 n4 按钮激活', report.btnN4active === true && report.btnN8active === false],
  ['n4 斜角不计 → 0', report.n4Diagonal === 0],
  ['n8 斜角计入 → 1', report.n8Diagonal === 1],
  ['开关切到 n8 并更新按钮态', report.afterToggleMode === 'n8' && report.btnN8activeAfter === true],
  ['切回 n4 并更新按钮态', report.afterToggleBack === 'n4' && report.btnN4activeAfter === true],
  ['提示文案随口径联动', /四邻域/.test(report.hintAfterN4) && /八邻域/.test(report.hintAfterN8)],
  ['对局记录写入切换条目', report.modeLogEntries === 2]
];

let failed = 0;
for (const [name, ok] of checks) {
  console.log((ok ? '  ok   ' : '  FAIL ') + name);
  if (!ok) failed++;
}
console.log('\n' + (failed === 0 ? '全部无头校验通过' : failed + ' 项未通过'));
process.exit(failed === 0 ? 0 : 1);
