/* ===== 04-ui.js · 交互与界面（计数口径可切换） ===== */
(function (global) {
  'use strict';

  const MG = global.MG;

  const APP = {
    state: null,
    viewPlayer: 1,
    hover: null,
    canvas: null,
    pendingPlayer: null,
    raf: 0
  };

  const $ = function (id) { return document.getElementById(id); };

  function toast(msg, kind) {
    const el = $('toast');
    el.textContent = msg;
    el.className = 'toast show' + (kind === 'bad' ? ' bad' : '');
    clearTimeout(toast._t);
    toast._t = setTimeout(function () { el.className = 'toast'; }, 1900);
  }

  function renderBoard() {
    if (!APP.state) return;
    MG.render(APP.canvas, APP.state, APP.viewPlayer, {
      hover: APP.hover,
      god: MG.CFG.godMode
    });
  }

  function updateHud() {
    const st = APP.state;
    const badge = $('turnBadge');
    if (st.over) {
      badge.textContent = '终局';
      badge.className = 'badge';
      $('moveCount').textContent = '共 ' + st.moveNo + ' 手';
      $('btnPass').disabled = true;
      return;
    }
    $('btnPass').disabled = false;
    badge.textContent = MG.colorName(APP.viewPlayer) + '方';
    badge.className = 'badge' + (APP.viewPlayer === 2 ? ' white' : '');
    $('moveCount').textContent = '第 ' + (st.moveNo + 1) + ' 手';
  }

  function updateStats() {
    const st = APP.state;
    $('statCaptures').textContent = st.captures[1] + ' / ' + st.captures[2];
    $('statClues').textContent = String(st.clues.length);
    $('statStrikes').textContent = st.strikes[1] + ' / ' + st.strikes[2];
  }

  function updateClues() {
    const st = APP.state;
    const list = $('clueList');
    const meta = MG.modeMeta();
    const mine = [];
    for (let r = 0; r < MG.SIZE; r++) {
      for (let c = 0; c < MG.SIZE; c++) {
        if (st.board[r][c] !== APP.viewPlayer) continue;
        const cl = MG.clueOf(st, r, c);
        mine.push({
          r: r,
          c: c,
          number: MG.countAdjacentOpponent(st.board, r, c, APP.viewPlayer),
          move: cl ? cl.move : null
        });
      }
    }
    if (!mine.length) {
      list.innerHTML = '<li class="clue-empty">还没有线索。落子会得到' + meta.noun + '。</li>';
      return;
    }
    mine.sort(function (a, b) { return (b.move || 0) - (a.move || 0); });
    let html = '';
    for (let i = 0; i < mine.length; i++) {
      const c = mine[i];
      html += '<li class="clue-item">' +
        '<span class="pt">' + MG.ptLabel(c.r, c.c) + '</span>' +
        '<span class="num">' + c.number + '</span>' +
        (c.move ? '<span class="mv">第 ' + c.move + ' 手</span>' : '') +
        '</li>';
    }
    list.innerHTML = html;
  }

  function entryText(entry) {
    const st = APP.state;
    const meta = MG.modeMeta();
    const mine = entry.player === APP.viewPlayer;
    const label = entry.r != null ? MG.ptLabel(entry.r, entry.c) : '';
    const visible = entry.r != null && MG.visibleTo(st, APP.viewPlayer, entry.r, entry.c);

    if (entry.type === 'pass') return '虚着';
    if (entry.type === 'mode') return entry.text || '计数口径切换';

    if (mine) {
      if (entry.type === 'ok') {
        let s = '落子 ' + label + '，' + meta.short + ' ' + entry.number;
        if (entry.captured) s += '，提 ' + entry.captured + ' 子';
        return s;
      }
      if (entry.type === 'strike') return '踩到对方棋子 ' + label + '，此手作废，位置已确认';
      if (entry.type === 'void') return '落子 ' + label + '，此手无效';
    } else {
      if (entry.type === 'ok') {
        let s = '落子 ' + (visible ? label : '（未探明）');
        if (entry.captured) s += '，提 ' + entry.captured + ' 子';
        return s;
      }
      return '落子（未探明）';
    }
    return '';
  }

  function updateLog() {
    const st = APP.state;
    const list = $('moveLog');
    if (!st.log.length) {
      list.innerHTML = '<li class="clue-empty">还没有落子。</li>';
      return;
    }
    let html = '';
    for (let i = 0; i < st.log.length; i++) {
      const e = st.log[i];
      const mine = e.player === APP.viewPlayer;
      html += '<li class="move-item ' + e.type + '">' +
        '<span class="no">' + (e.move != null ? e.move : '·') + '</span>' +
        '<span class="who ' + (e.player === 1 ? 'b' : e.player === 2 ? 'w' : 'm') + '">' +
        (e.player ? MG.colorName(e.player) : '系统') + '</span>' +
        '<span class="body">' + entryText(e) + '</span>' +
        '</li>';
    }
    list.innerHTML = html;
    list.scrollTop = list.scrollHeight;
  }

  function updateAll() {
    updateHud();
    updateStats();
    updateClues();
    updateLog();
    renderBoard();
  }

  function scheduleRender() {
    if (APP.raf) return;
    APP.raf = requestAnimationFrame(function () {
      APP.raf = 0;
      renderBoard();
    });
  }

  /* ---------- 计数口径开关 ---------- */
  function updateModeSwitch() {
    const mode = MG.CFG.clueMode;
    const btnN4 = $('modeN4');
    const btnN8 = $('modeN8');
    if (btnN4) btnN4.classList.toggle('active', mode === 'n4');
    if (btnN8) btnN8.classList.toggle('active', mode === 'n8');
  }

  function updateHint() {
    const meta = MG.modeMeta();
    const hint = $('boardHint');
    if (!hint) return;
    hint.innerHTML =
      '点交叉点落子，<b>雾里的点也能落</b>。落空点会得到' + meta.name + meta.noun +
      '（' + meta.range + '）；踩到对方子，这手作废但会确认它的位置。';
  }

  function setClueMode(mode) {
    if (!MG.CLUE_MODES[mode]) return;
    if (MG.CFG.clueMode === mode) return;
    MG.CFG.clueMode = mode;
    const meta = MG.modeMeta();
    if (APP.state) {
      APP.state.clueMode = mode;
      APP.state.log.push({
        move: APP.state.moveNo,
        player: 0,
        type: 'mode',
        text: '计数口径切换为' + meta.name + '（' + meta.range + '），既有线索按新口径实时重算'
      });
    }
    updateModeSwitch();
    updateHint();
    updateAll();
    toast('计数口径：' + meta.name + ' ' + meta.range);
  }

  function createMatch() {
    APP.state = MG.createState();
    APP.viewPlayer = 1;
    APP.hover = null;
    APP.pendingPlayer = null;
    $('handoff').classList.add('hidden');
    $('revealOverlay').classList.add('hidden');
    $('revealBar').classList.add('hidden');
    updateModeSwitch();
    updateHint();
    updateAll();
  }

  function showHandoff(nextPlayer) {
    APP.pendingPlayer = nextPlayer;
    $('handoffTitle').textContent = '请交给' + MG.colorName(nextPlayer) + '方';
    $('handoffSub').textContent = '确认对方看不到屏幕后，再点下面的按钮';
    $('btnHandoffContinue').textContent = '我是' + MG.colorName(nextPlayer) + '方，继续';
    const ring = $('handoffRing');
    ring.textContent = nextPlayer === 1 ? '●' : '○';
    ring.style.color = nextPlayer === 1 ? '#8794a8' : '#f3f1ea';
    $('handoff').classList.remove('hidden');
  }

  function rbItem(label, val) {
    return '<span class="rb-item">' + label + '<b>' + val + '</b></span>';
  }

  function showReveal() {
    const st = APP.state;
    renderBoard();
    const bar = $('revealBar');
    bar.innerHTML =
      '<span class="rb-title">全盘已还原</span>' +
      '<span class="rb-items">' +
      rbItem('总手数', st.moveNo) +
      rbItem('提子 黑/白', st.captures[1] + ' / ' + st.captures[2]) +
      rbItem('踩中 黑/白', st.strikes[1] + ' / ' + st.strikes[2]) +
      rbItem('线索', st.clues.length) +
      '</span>' +
      '<button class="primary" id="btnRevealAgain">再来一局</button>';
    bar.classList.remove('hidden');
    $('btnRevealAgain').addEventListener('click', function () {
      createMatch();
      toast('已重开');
    });
  }

  function queueHandoff(st) {
    APP.waiting = true;
    setTimeout(function () {
      APP.waiting = false;
      if (APP.state !== st || st.over) return;
      showHandoff(MG.other(APP.viewPlayer));
    }, 850);
  }

  function handleCell(r, c) {
    const st = APP.state;
    if (!st || st.over || st.revealed) return;
    if (APP.waiting) return;
    if (st.turn !== APP.viewPlayer) {
      toast('还没轮到你', 'bad');
      return;
    }

    const res = MG.applyMove(st, r, c);

    if (res.status === 'invalid') {
      toast(res.message || '这一步不成立', 'bad');
      return;
    }

    const meta = MG.modeMeta();
    if (res.status === 'ok') {
      toast('落子 ' + MG.ptLabel(r, c) + '，' + meta.short + ' ' + res.number +
        (res.captured ? '，提 ' + res.captured + ' 子' : ''));
    } else if (res.status === 'strike') {
      toast('踩到对方棋子，此手作废，位置已确认');
    } else if (res.status === 'void') {
      toast('此手无效');
    }

    updateAll();

    if (st.over) {
      showReveal();
      return;
    }
    queueHandoff(st);
  }

  function handlePass() {
    const st = APP.state;
    if (!st || st.over || st.revealed) return;
    if (APP.waiting) return;
    if (st.turn !== APP.viewPlayer) {
      toast('还没轮到你', 'bad');
      return;
    }
    const res = MG.applyPass(st);
    toast('虚着');
    updateAll();
    if (st.over) {
      showReveal();
      return;
    }
    queueHandoff(st);
  }

  /* ---------- 规则 ---------- */
  function modeRuleBlock(modeId, active) {
    const m = MG.CLUE_MODES[modeId];
    return '<li' + (active ? ' style="color:#e8eef7;font-weight:600"' : '') + '>' +
      '<b>' + m.name + '（' + m.range + '）</b>：' + m.desc +
      (active ? '　<span class="chip">当前生效</span>' : '') +
      '</li>';
  }

  function fillRules() {
    const body = $('rulesBody');
    const cur = MG.CFG.clueMode;
    body.innerHTML =
      '<h3>一局怎么走</h3>' +
      '<ul>' +
      '<li>9 路棋盘，开局空盘，交叉点落子，黑先。</li>' +
      '<li>每手二选一：落子，或虚着。</li>' +
      '<li>双方连续虚着，终局，揭盘。</li>' +
      '</ul>' +

      '<h3>落子的三种结果</h3>' +
      '<table class="rule-table">' +
      '<tr><th>落在</th><th>结果</th></tr>' +
      '<tr><td>空点</td><td>按围棋结算气、提子、禁自杀、劫。成功时这手成立，并返回一个邻敌数；失败（自杀/劫）时此手作废、消耗回合、<b>不告诉原因</b>。</td></tr>' +
      '<tr><td>对方子</td><td>此手作废、消耗回合。但你会永久确认这个位置，那个子从此对你可见。<b>不返回数字。</b></td></tr>' +
      '<tr><td>自己子</td><td>完全无效，不消耗回合。</td></tr>' +
      '</table>' +

      '<h3>邻敌数怎么数（顶栏开关切换）</h3>' +
      '<ul>' +
      modeRuleBlock('n4', cur === 'n4') +
      modeRuleBlock('n8', cur === 'n8') +
      '<li>数字挂在你自己的子上，随棋盘<b>实时刷新</b>：邻点被对方落子会 +1，邻点被你提空会 -1。</li>' +
      '<li>对局中切换口径，既有线索立即按新口径重算，不需要重开。</li>' +
      '</ul>' +

      '<h3>你能看到什么</h3>' +
      '<ul>' +
      '<li>你的子。</li>' +
      '<li>你踩中过的位置，永久照亮。</li>' +
      '<li>其余全是雾：可能有子，可能没有。</li>' +
      '<li>对方落子后，只有落在你能看到的位置，你才知道坐标。</li>' +
      '</ul>' +

      '<h3>揭盘</h3>' +
      '<ul>' +
      '<li>双方连续虚着，撤掉全部迷雾，显示真实棋盘。</li>' +
      '<li>不算目，你们自己数。</li>' +
      '</ul>' +

      '<h3>这一版不做的</h3>' +
      '<ul>' +
      '<li>不做标记，不做猜子奖惩。</li>' +
      '<li>不做眼（第二层），不做视野时效（第三层）。</li>' +
      '<li>不做贴目、不做自动数地。</li>' +
      '</ul>';

    $('rulesetTag').textContent = MG.RULESET_ID + ' · ' + MG.modeMeta().name;
  }

  /* ---------- 自检 ---------- */
  function renderTests(out) {
    const summary = $('testSummary');
    const list = $('testList');
    const pass = out.filter(function (t) { return t.ok; }).length;
    const fail = out.length - pass;
    summary.innerHTML = '共 ' + out.length + ' 项 · ' +
      '<span class="' + (fail ? 'bad' : 'ok') + '">' + pass + ' 通过</span>' +
      (fail ? ' · <span class="bad">' + fail + ' 失败</span>' : '');
    let html = '';
    for (let i = 0; i < out.length; i++) {
      const t = out[i];
      html += '<div class="test-item ' + (t.ok ? 'pass' : 'fail') + '">' +
        '<span class="mark">' + (t.ok ? '✓' : '✕') + '</span>' +
        '<span class="desc">' + t.name + (t.ok ? '' : ' — ' + (t.msg || '')) + '</span>' +
        '</div>';
    }
    list.innerHTML = html;
  }

  function runTests() {
    const out = MG.runTests();
    renderTests(out);
    return out;
  }

  /* ---------- 初始化 ---------- */
  function boot() {
    APP.canvas = $('boardCanvas');

    APP.canvas.addEventListener('mousemove', function (e) {
      const hit = MG.hitTest(APP.canvas, e.clientX, e.clientY);
      const prev = APP.hover;
      APP.hover = hit;
      if ((prev && !hit) || (!prev && hit) ||
        (prev && hit && (prev.r !== hit.r || prev.c !== hit.c))) {
        scheduleRender();
      }
    });

    APP.canvas.addEventListener('mouseleave', function () {
      if (APP.hover) {
        APP.hover = null;
        scheduleRender();
      }
    });

    APP.canvas.addEventListener('click', function (e) {
      const hit = MG.hitTest(APP.canvas, e.clientX, e.clientY);
      if (hit) handleCell(hit.r, hit.c);
    });

    $('btnHandoffContinue').addEventListener('click', function () {
      APP.viewPlayer = APP.pendingPlayer || APP.state.turn;
      APP.state.turn = APP.viewPlayer;
      $('handoff').classList.add('hidden');
      updateAll();
    });

    $('btnPass').addEventListener('click', handlePass);

    $('btnRestart').addEventListener('click', function () {
      createMatch();
      toast('已重开');
    });

    $('btnRevealRestart').addEventListener('click', function () {
      createMatch();
      toast('已重开');
    });

    $('modeN4').addEventListener('click', function () { setClueMode('n4'); });
    $('modeN8').addEventListener('click', function () { setClueMode('n8'); });

    $('btnRules').addEventListener('click', function () {
      fillRules();
      $('rulesOverlay').classList.remove('hidden');
    });

    $('btnSelfTest').addEventListener('click', function () {
      $('testOverlay').classList.remove('hidden');
      runTests();
    });

    $('btnRerunTests').addEventListener('click', runTests);

    const closers = document.querySelectorAll('[data-close]');
    for (let i = 0; i < closers.length; i++) {
      closers[i].addEventListener('click', function () {
        const id = this.getAttribute('data-close');
        if (id) $(id).classList.add('hidden');
      });
    }

    window.addEventListener('keydown', function (e) {
      if (e.key === 'g' || e.key === 'G') {
        MG.CFG.godMode = !MG.CFG.godMode;
        toast(MG.CFG.godMode ? '上帝视角：开' : '上帝视角：关');
        scheduleRender();
      }
      if (e.key === 'Escape') {
        $('rulesOverlay').classList.add('hidden');
        $('testOverlay').classList.add('hidden');
      }
    });

    window.addEventListener('resize', scheduleRender);

    $('boardLoading').style.display = 'none';
    createMatch();
  }

  global.MG.APP = APP;
  global.MG.toast = toast;
  global.MG.createMatch = createMatch;
  global.MG.refresh = updateAll;
  global.MG.setClueMode = setClueMode;
  global.MG.runTests = runTests;
  global.MG.boot = boot;
})(typeof window !== 'undefined' ? window : globalThis);
