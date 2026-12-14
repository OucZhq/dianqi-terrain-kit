const fs = require('fs');
const path = require('path');
const vm = require('vm');

const src = path.join(__dirname, 'src');
const sandbox = {};
sandbox.window = sandbox;
sandbox.globalThis = sandbox;
sandbox.console = console;
sandbox.setTimeout = setTimeout;
sandbox.clearTimeout = clearTimeout;

for (const f of ['01-config.js', '02-engine.js', '05-tests.js']) {
  vm.runInNewContext(fs.readFileSync(path.join(src, f), 'utf8'), sandbox, { filename: f });
}

const MG = sandbox.MG;
if (!MG || typeof MG.runTests !== 'function') {
  console.error('MG.runTests 未导出');
  process.exit(2);
}

const out = MG.runTests();
let pass = 0;
for (const t of out) {
  if (t.ok) {
    pass++;
    console.log('  ok   ' + t.name);
  } else {
    console.log('  FAIL ' + t.name + ' — ' + t.msg);
  }
}
console.log('\n' + pass + '/' + out.length + ' passed');
process.exit(pass === out.length ? 0 : 1);
