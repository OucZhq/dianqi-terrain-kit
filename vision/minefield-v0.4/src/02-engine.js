/* ===== 02-engine.js · 围棋规则 + 可切换邻域计数的扫雷式信息结算 ===== */
(function (global) {
  'use strict';

  const MG = global.MG;
  const SIZE = MG.SIZE;

  /* ---------- 邻接 ---------- */
  function n4(r, c) {
    const out = [];
    if (r > 0) out.push([r - 1, c]);
    if (r < SIZE - 1) out.push([r + 1, c]);
    if (c > 0) out.push([r, c - 1]);
    if (c < SIZE - 1) out.push([r, c + 1]);
    return out;
  }

  function n8(r, c) {
    const out = [];
    for (let dr = -1; dr <= 1; dr++) {
      for (let dc = -1; dc <= 1; dc++) {
        if (!dr && !dc) continue;
        const nr = r + dr, nc = c + dc;
        if (nr >= 0 && nr < SIZE && nc >= 0 && nc < SIZE) out.push([nr, nc]);
      }
    }
    return out;
  }

  /* ---------- 棋团与气，四邻接 ---------- */
  function collectGroup(board, r, c) {
    const color = board[r][c];
    if (!color) return null;
    const stones = new Set();
    const libs = new Set();
    const stack = [[r, c]];
    stones.add(r * SIZE + c);
    while (stack.length) {
      const cell = stack.pop();
      const rr = cell[0], cc = cell[1];
      const ns = n4(rr, cc);
      for (let i = 0; i < ns.length; i++) {
        const nr = ns[i][0], nc = ns[i][1];
        const v = board[nr][nc];
        const k = nr * SIZE + nc;
        if (v === 0) {
          libs.add(k);
        } else if (v === color && !stones.has(k)) {
          stones.add(k);
          stack.push([nr, nc]);
        }
      }
    }
    return { stones: stones, libs: libs, color: color };
  }

  function boardHash(board) {
    let s = '';
    for (let r = 0; r < SIZE; r++) {
      for (let c = 0; c < SIZE; c++) s += board[r][c];
    }
    return s;
  }

  /* ---------- 模拟落子 ---------- */
  function tryPlace(state, r, c, player) {
    if (state.board[r][c] !== 0) return { ok: false, reason: 'occupied' };
    const b = MG.cloneBoard(state.board);
    b[r][c] = player;
    const opp = MG.other(player);
    const captured = [];

    const ns = n4(r, c);
    for (let i = 0; i < ns.length; i++) {
      const nr = ns[i][0], nc = ns[i][1];
      if (b[nr][nc] === opp) {
        const g = collectGroup(b, nr, nc);
        if (g && g.libs.size === 0) {
          g.stones.forEach(function (k) {
            const rr = Math.floor(k / SIZE), cc = k % SIZE;
            b[rr][cc] = 0;
            captured.push([rr, cc]);
          });
        }
      }
    }

    const mine = collectGroup(b, r, c);
    if (!mine || mine.libs.size === 0) {
      return { ok: false, reason: 'suicide' };
    }

    const hash = boardHash(b);
    if (state.koHash && hash === state.koHash && captured.length === 1) {
      return { ok: false, reason: 'ko' };
    }

    return { ok: true, board: b, captured: captured, hash: hash };
  }

  /* ---------- 线索计数：按当前 CFG.clueMode 选择邻域 ----------
   * n4：四邻域对方子数（0–4）；n8：八邻域对方子数（0–8）。
   * 只数对方棋子，己方子占槽不计，空点不计，棋盘外不计；按传入盘面实时计算。 */
  function countAdjacentOpponent(board, r, c, player) {
    const opp = MG.other(player);
    const ns = MG.CFG.clueMode === 'n8' ? n8(r, c) : n4(r, c);
    let n = 0;
    for (let i = 0; i < ns.length; i++) {
      if (board[ns[i][0]][ns[i][1]] === opp) n++;
    }
    return n;
  }

  /* ---------- 一手结算 ---------- */
  function applyMove(state, r, c) {
    if (state.over || state.revealed) return { status: 'blocked' };
    const player = state.turn;
    const v = state.board[r][c];

    // 自己的子：完全无效，不消耗回合
    if (v === player) {
      return {
        status: 'invalid',
        reason: 'own',
        consumesTurn: false,
        message: '这里是你自己的子'
      };
    }

    // 踩到对方子：作废 + 消耗回合 + 确认位置
    if (v === MG.other(player)) {
      state.discovered[player].add(r * SIZE + c);
      state.strikes[player] += 1;
      state.moveNo += 1;
      state.passStreak = 0;
      state.koHash = null;
      state.lastMove = { r: r, c: c, type: 'strike', player: player };
      state.log.push({
        move: state.moveNo,
        player: player,
        type: 'strike',
        r: r,
        c: c,
        text: '踩到对方棋子，此手作废，位置已确认'
      });
      state.turn = MG.other(player);
      return { status: 'strike', r: r, c: c, consumesTurn: true };
    }

    // 空点
    const hashBefore = boardHash(state.board);
    const res = tryPlace(state, r, c, player);

    if (!res.ok) {
      state.moveNo += 1;
      state.passStreak = 0;
      state.koHash = null;
      state.lastMove = { r: r, c: c, type: 'void', player: player };
      state.log.push({
        move: state.moveNo,
        player: player,
        type: 'void',
        r: r,
        c: c,
        text: '此手无效，原因不公开'
      });
      state.turn = MG.other(player);
      return {
        status: 'void',
        r: r,
        c: c,
        reason: res.reason,
        consumesTurn: true
      };
    }

    state.board = res.board;
    state.moveNo += 1;
    state.passStreak = 0;
    state.captures[player] += res.captured.length;
    const number = countAdjacentOpponent(res.board, r, c, player);
    state.clues.push({
      r: r,
      c: c,
      player: player,
      move: state.moveNo
    });
    state.koHash = res.captured.length === 1 ? hashBefore : null;
    state.history.push(res.hash);
    state.lastMove = { r: r, c: c, type: 'ok', player: player };
    state.log.push({
      move: state.moveNo,
      player: player,
      type: 'ok',
      r: r,
      c: c,
      number: number,
      captured: res.captured.length,
      text: ''
    });
    state.turn = MG.other(player);
    return {
      status: 'ok',
      r: r,
      c: c,
      number: number,
      captured: res.captured.length
    };
  }

  /* ---------- 虚着 ---------- */
  function applyPass(state) {
    if (state.over || state.revealed) return { status: 'blocked' };
    const player = state.turn;
    state.moveNo += 1;
    state.passStreak += 1;
    state.koHash = null;
    state.lastMove = { type: 'pass', player: player };
    state.log.push({
      move: state.moveNo,
      player: player,
      type: 'pass',
      text: '虚着'
    });
    if (state.passStreak >= 2) {
      state.over = true;
      state.revealed = true;
    }
    state.turn = MG.other(player);
    return { status: 'pass', over: state.over };
  }

  /* ---------- 可见性 ---------- */
  function visibleTo(state, player, r, c) {
    if (state.revealed) return true;
    if (state.board[r][c] === player) return true;
    if (state.discovered[player].has(r * SIZE + c)) return true;
    return false;
  }

  function clueOf(state, r, c) {
    const color = state.board[r][c];
    if (!color) return null;
    for (let i = state.clues.length - 1; i >= 0; i--) {
      const cl = state.clues[i];
      if (cl.r === r && cl.c === c && cl.player === color) {
        return {
          r: r,
          c: c,
          player: color,
          move: cl.move,
          number: countAdjacentOpponent(state.board, r, c, color)
        };
      }
    }
    return null;
  }

  function visibilityCount(state, player) {
    let n = 0;
    for (let r = 0; r < SIZE; r++) {
      for (let c = 0; c < SIZE; c++) {
        if (visibleTo(state, player, r, c)) n++;
      }
    }
    return n;
  }

  global.MG.n4 = n4;
  global.MG.n8 = n8;
  global.MG.collectGroup = collectGroup;
  global.MG.boardHash = boardHash;
  global.MG.tryPlace = tryPlace;
  global.MG.countAdjacentOpponent = countAdjacentOpponent;
  global.MG.applyMove = applyMove;
  global.MG.applyPass = applyPass;
  global.MG.visibleTo = visibleTo;
  global.MG.clueOf = clueOf;
  global.MG.visibilityCount = visibilityCount;
})(typeof window !== 'undefined' ? window : globalThis);
