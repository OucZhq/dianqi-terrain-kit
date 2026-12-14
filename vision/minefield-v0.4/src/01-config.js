/* ===== 01-config.js · 规则集与基础状态 ===== */
(function (global) {
  'use strict';

  const RULESET_ID = 'minefield-go-v0.4-dual';
  const SIZE = 9;

  // 线索口径（视野计数法）：
  //  'n4' — 四邻域：上下左右四个方向的对方子数（0–4），不含斜角（v0.3 口径）
  //  'n8' — 八邻域：上下左右 + 四个斜角，共 8 个点的对方子数（0–8）（v0.2 口径）
  const CLUE_MODES = {
    n4: {
      id: 'n4',
      name: '四邻域',
      short: '邻敌',
      noun: '邻敌数',
      range: '0–4',
      desc: '只数上下左右四个方向上的对方棋子，不含斜角；己方子占槽不计，空点不计，棋盘外不计。'
    },
    n8: {
      id: 'n8',
      name: '八邻域',
      short: '数字',
      noun: '数字',
      range: '0–8',
      desc: '数上下左右 + 四个斜角共 8 个点上的对方棋子；己方子占槽不计，空点不计，棋盘外不计。'
    }
  };

  const CFG = {
    size: SIZE,
    handoff: true,
    godMode: false,
    clueMode: 'n4'
  };

  // 空盘开局
  const START_STONES = [];

  function keyOf(r, c) { return r * SIZE + c; }
  function rcOf(k) { return [Math.floor(k / SIZE), k % SIZE]; }
  function colLabel(c) { return String.fromCharCode(65 + c); }
  function ptLabel(r, c) { return colLabel(c) + r; }
  function other(p) { return p === 1 ? 2 : 1; }
  function colorName(p) { return p === 1 ? '黑' : '白'; }

  function modeMeta() {
    return CLUE_MODES[CFG.clueMode] || CLUE_MODES.n4;
  }

  function makeEmptyBoard() {
    const b = [];
    for (let r = 0; r < SIZE; r++) b.push(new Array(SIZE).fill(0));
    return b;
  }

  function cloneBoard(board) {
    return board.map(function (row) { return row.slice(); });
  }

  function createState(opts) {
    opts = opts || {};
    const board = makeEmptyBoard();
    if (opts.startStones !== false) {
      for (let i = 0; i < START_STONES.length; i++) {
        const s = START_STONES[i];
        board[s.r][s.c] = s.p;
      }
    }
    return {
      ruleset: RULESET_ID,
      clueMode: CFG.clueMode,
      board: board,
      turn: 1,
      moveNo: 0,
      passStreak: 0,
      over: false,
      revealed: false,
      captures: { 1: 0, 2: 0 },
      strikes: { 1: 0, 2: 0 },
      clues: [],
      log: [],
      discovered: { 1: new Set(), 2: new Set() },
      history: [],
      koHash: null,
    };
  }

  global.MG = global.MG || {};
  global.MG.RULESET_ID = RULESET_ID;
  global.MG.SIZE = SIZE;
  global.MG.CFG = CFG;
  global.MG.CLUE_MODES = CLUE_MODES;
  global.MG.modeMeta = modeMeta;
  global.MG.START_STONES = START_STONES;
  global.MG.keyOf = keyOf;
  global.MG.rcOf = rcOf;
  global.MG.colLabel = colLabel;
  global.MG.ptLabel = ptLabel;
  global.MG.other = other;
  global.MG.colorName = colorName;
  global.MG.makeEmptyBoard = makeEmptyBoard;
  global.MG.cloneBoard = cloneBoard;
  global.MG.createState = createState;
})(typeof window !== 'undefined' ? window : globalThis);
