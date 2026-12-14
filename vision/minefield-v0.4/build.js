const fs = require('fs');
const path = require('path');

const dir = __dirname;
const src = path.join(dir, 'src');
const js = ['01-config.js', '02-engine.js', '03-render.js', '04-ui.js', '05-tests.js', '06-main.js'];

let out = fs.readFileSync(path.join(src, 'head.html'), 'utf8');
out += '\n<script>\n';
for (const f of js) {
  out += fs.readFileSync(path.join(src, f), 'utf8');
  if (!out.endsWith('\n')) out += '\n';
}
out += fs.readFileSync(path.join(src, 'tail.html'), 'utf8');

const target = path.join(dir, '扫雷视野demo_v0.4.html');
fs.writeFileSync(target, out, 'utf8');
console.log('written ' + target + ' ' + Buffer.byteLength(out, 'utf8') + ' bytes');
