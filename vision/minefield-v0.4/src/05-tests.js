/* ===== 05-tests.js · 规则自检（n4 / n8 两套口径） ===== */
(function (global) {
  'use strict';

  const MG = global.MG;
  const DEFAULT_MODE = 'n4';

  function runTests() {
    const out = [];

    function t(name, fn) {
      const prev = MG.CFG.clueMode;
      try {
        fn();
        out.push({ name: name, ok: true });
      } catch (e) {
        out.push({ name: name, ok: false, msg: e && e.message ? e.message : String(e) });
      } finally {
        MG.CFG.clueMode = prev;
      }
    }

    function withMode(mode, fn) {
      MG.CFG.clueMode = mode;
      fn();
    }

    function eq(a, b, label) {
      if (a !== b) throw new Error((label || '') + ' 期望 ' + b + '，实际 ' + a);
    }

    function ok(v, label) {
      if (!v) throw new Error(label || '断言失败');
    }

    /* ---------- 通用规则（与口径无关） ---------- */

    t('初始状态：空盘，黑先', function () {
      const st = MG.createState();
      let stones = 0;
      for (let r = 0; r < MG.SIZE; r++) {
        for (let c = 0; c < MG.SIZE; c++) {
          if (st.board[r][c]) stones++;
        }
      }
      eq(stones, 0, '棋盘上不应有子');
      eq(st.turn, 1, '先手');
      eq(st.moveNo, 0, '手数');
      eq(st.clueMode, MG.CFG.clueMode, '开局记录当前口径');
    });

    t('踩到对方子：作废、消耗回合、位置确认', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][3] = 1;
      st.board[3][5] = 2;
      st.turn = 1;
      const res = MG.applyMove(st, 3, 5);
      eq(res.status, 'strike', '状态');
      ok(res.number === undefined, '踩子不返回数字');
      eq(st.moveNo, 1, '消耗一手');
      eq(st.turn, 2, '切换回合');
      eq(st.strikes[1], 1, '踩中计数');
      ok(st.discovered[1].has(MG.keyOf(3, 5)), '位置已确认');
      ok(MG.visibleTo(st, 1, 3, 5), '确认后可见');
      eq(st.board[3][5], 2, '对方子仍在');
    });

    t('落在自己的子上：完全无效，不消耗回合', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][3] = 1;
      st.turn = 1;
      const res = MG.applyMove(st, 3, 3);
      eq(res.status, 'invalid', '状态');
      eq(st.moveNo, 0, '不消耗手数');
      eq(st.turn, 1, '不切换回合');
    });

    t('自杀：作废、消耗回合、原因不公开', function () {
      const st = MG.createState({ startStones: false });
      st.board[0][1] = 2;
      st.board[1][0] = 2;
      st.turn = 1;
      const res = MG.applyMove(st, 0, 0);
      eq(res.status, 'void', '状态');
      eq(res.reason, 'suicide', '原因');
      eq(st.moveNo, 1, '消耗一手');
      eq(st.turn, 2, '切换回合');
      eq(st.board[0][0], 0, '棋盘未变');
    });

    t('劫：回提同形被禁', function () {
      const st = MG.createState({ startStones: false });
      st.board[0][1] = 2;
      st.board[0][2] = 1;
      st.board[1][1] = 1;
      const b2 = MG.cloneBoard(st.board);
      b2[0][0] = 1;
      b2[0][1] = 0;
      st.koHash = MG.boardHash(b2);
      const res = MG.tryPlace(st, 0, 0, 1);
      eq(res.ok, false, '应被禁');
      eq(res.reason, 'ko', '原因');
    });

    t('提一子后设置劫禁，多子提不设置', function () {
      const st1 = MG.createState({ startStones: false });
      st1.board[0][1] = 2;
      st1.board[0][2] = 1;
      st1.board[1][1] = 1;
      st1.turn = 1;
      MG.applyMove(st1, 0, 0);
      ok(st1.koHash !== null, '单子提应设劫禁');

      const st2 = MG.createState({ startStones: false });
      st2.board[0][1] = 2;
      st2.board[0][2] = 2;
      st2.board[0][3] = 1;
      st2.board[1][0] = 1;
      st2.board[1][1] = 1;
      st2.board[1][2] = 1;
      st2.turn = 1;
      const r2 = MG.applyMove(st2, 0, 0);
      eq(r2.captured, 2, '提两子');
      ok(st2.koHash === null, '多子提不设劫禁');
    });

    t('连续两虚着：终局并揭盘', function () {
      const st = MG.createState();
      MG.applyPass(st);
      eq(st.over, false, '第一虚着不终局');
      MG.applyPass(st);
      eq(st.over, true, '第二虚着终局');
      eq(st.revealed, true, '自动揭盘');
    });

    t('可见性：己方子可见，敌方子默认不可见', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][3] = 1;
      st.board[3][5] = 2;
      ok(MG.visibleTo(st, 1, 3, 3), '己方子');
      ok(!MG.visibleTo(st, 1, 3, 5), '未踩的敌方子');
    });

    t('揭盘后全部可见', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][5] = 2;
      st.revealed = true;
      ok(MG.visibleTo(st, 1, 3, 5), '揭盘后可见');
      ok(MG.visibleTo(st, 2, 3, 5), '双方都可见');
    });

    t('线索查询返回该点最新一条，数字随盘面重算', function () {
      const st = MG.createState({ startStones: false });
      st.board[2][2] = 1;
      st.clues.push({ r: 2, c: 2, player: 1, move: 1 });
      st.clues.push({ r: 2, c: 2, player: 1, move: 9 });
      const cl = MG.clueOf(st, 2, 2);
      ok(cl && cl.move === 9, '取最新');
      eq(cl.number, 0, '邻域无子时为 0');
    });

    t('棋子被提后该点不再返回线索', function () {
      const st = MG.createState({ startStones: false });
      st.board[0][1] = 2;
      st.board[0][2] = 1;
      st.board[1][1] = 1;
      st.turn = 1;
      MG.applyMove(st, 0, 0);
      eq(MG.clueOf(st, 0, 1), null, '被提点无线索');
    });

    t('踩中后可见性随确认保留', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][5] = 2;
      st.discovered[1].add(MG.keyOf(3, 5));
      ok(MG.visibleTo(st, 1, 3, 5), '确认点可见');
    });

    t('棋团四邻接：斜向不相连', function () {
      const b = MG.makeEmptyBoard();
      b[3][3] = 1;
      b[4][4] = 1;
      const g = MG.collectGroup(b, 3, 3);
      eq(g.stones.size, 1, '斜向不算同团');
    });

    t('棋团气：四邻接空点', function () {
      const b = MG.makeEmptyBoard();
      b[0][0] = 1;
      const g = MG.collectGroup(b, 0, 0);
      eq(g.libs.size, 2, '角上一子两气');
    });

    t('提子后对方棋团消失', function () {
      const st = MG.createState({ startStones: false });
      st.board[0][1] = 2;
      st.board[0][2] = 1;
      st.board[1][1] = 1;
      st.turn = 1;
      MG.applyMove(st, 0, 0);
      eq(st.board[0][1], 0, '被提子清空');
      eq(st.captures[1], 1, '黑方提子计数');
    });

    t('虚着清空劫禁', function () {
      const st = MG.createState();
      st.koHash = 'x';
      MG.applyPass(st);
      ok(st.koHash === null, '虚着后劫禁清空');
    });

    t('手数在无效手与踩子时都推进', function () {
      const st = MG.createState({ startStones: false });
      st.board[0][1] = 2;
      st.board[1][0] = 2;
      st.turn = 1;
      MG.applyMove(st, 0, 0);
      eq(st.moveNo, 1, '无效手推进');
      st.turn = 1;
      st.board[4][4] = 2;
      MG.applyMove(st, 4, 4);
      eq(st.moveNo, 2, '踩子推进');
    });

    t('可见点计数随确认增加', function () {
      const st = MG.createState({ startStones: false });
      st.board[3][3] = 1;
      st.board[3][5] = 2;
      const before = MG.visibilityCount(st, 1);
      st.discovered[1].add(MG.keyOf(3, 5));
      const after = MG.visibilityCount(st, 1);
      eq(after, before + 1, '确认后多一个可见点');
    });

    /* ---------- n4：四邻域口径（v0.3） ---------- */

    t('[n4] 四邻域对方子数：空盘 0、满邻 4、角上最多 2', function () {
      withMode('n4', function () {
        const b = MG.makeEmptyBoard();
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 0, '空盘无子');
        const ns = MG.n4(4, 4);
        for (let i = 0; i < ns.length; i++) b[ns[i][0]][ns[i][1]] = 2;
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 4, '满四邻对方子');
        const b2 = MG.makeEmptyBoard();
        b2[1][0] = 2; b2[0][1] = 2;
        eq(MG.countAdjacentOpponent(b2, 0, 0, 1), 2, '角上两邻');
      });
    });

    t('[n4] 只数对方子：己方子不计，斜角不计', function () {
      withMode('n4', function () {
        const b = MG.makeEmptyBoard();
        b[4][4] = 1;
        b[3][4] = 2; // 上方对方子
        b[5][4] = 1; // 下方己方子，占槽不计
        b[4][3] = 2; // 左方对方子
        b[3][3] = 2; // 斜角对方子，四邻域外
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 2, '只计上下左右两颗对方子');
      });
    });

    t('[n4] 三对方一己方：数字为 3', function () {
      withMode('n4', function () {
        const b = MG.makeEmptyBoard();
        b[4][4] = 1;
        b[3][4] = 2;
        b[5][4] = 2;
        b[4][3] = 2;
        b[4][5] = 1; // 己方
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 3, '三对方一己方 → 3');
      });
    });

    t('[n4] 落空点后返回邻敌数（空盘中腹为 0）', function () {
      withMode('n4', function () {
        const st = MG.createState({ startStones: false });
        st.turn = 1;
        const res = MG.applyMove(st, 4, 4);
        eq(res.status, 'ok', '状态');
        eq(res.number, 0, '空盘中腹无邻敌');
      });
    });

    t('[n4] 提子后实时数字只计剩余邻敌', function () {
      withMode('n4', function () {
        const st = MG.createState({ startStones: false });
        st.board[0][1] = 2;
        st.board[0][2] = 1;
        st.board[1][1] = 1;
        st.turn = 1;
        const res = MG.applyMove(st, 0, 0);
        eq(res.status, 'ok', '状态');
        eq(res.captured, 1, '提子数');
        eq(st.board[0][1], 0, '白子已被提');
        eq(res.number, 0, '被提点已空，不计入实时数字');
      });
    });

    t('[n4] 落子成功后记录线索，邻敌数实时计算', function () {
      withMode('n4', function () {
        const st = MG.createState({ startStones: false });
        st.turn = 1;
        MG.applyMove(st, 4, 4);
        eq(st.clues.length, 1, '线索数');
        eq(st.clues[0].player, 1, '线索归属');
        eq(st.clues[0].move, 1, '线索手数');
        const cl = MG.clueOf(st, 4, 4);
        ok(cl && cl.number === 0, 'clueOf 返回实时邻敌数');
      });
    });

    t('[n4] 邻点被对方占据 +1；斜角落子不影响', function () {
      withMode('n4', function () {
        const st = MG.createState({ startStones: false });
        st.turn = 1;
        MG.applyMove(st, 4, 4);
        eq(MG.clueOf(st, 4, 4).number, 0, '初始无邻敌');
        st.turn = 2;
        const res = MG.applyMove(st, 3, 4);
        eq(res.status, 'ok', '白落正交邻点');
        eq(MG.clueOf(st, 4, 4).number, 1, '邻点被占后为 1');
        st.turn = 2;
        const res2 = MG.applyMove(st, 3, 3);
        eq(res2.status, 'ok', '白落斜角');
        eq(MG.clueOf(st, 4, 4).number, 1, '斜角不改变数字');
      });
    });

    /* ---------- n8：八邻域口径（v0.2） ---------- */

    t('[n8] 八邻域计数：只数对方子，满邻 8、远处子不计', function () {
      withMode('n8', function () {
        const b = MG.makeEmptyBoard();
        const ns = MG.n8(4, 4);
        for (let i = 0; i < ns.length; i++) b[ns[i][0]][ns[i][1]] = 2;
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 8, '满八邻域');
        b[0][0] = 2;
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 8, '远处子不计');
      });
    });

    t('[n8] 八邻域不含中心点', function () {
      withMode('n8', function () {
        const b = MG.makeEmptyBoard();
        b[4][4] = 2;
        eq(MG.countAdjacentOpponent(b, 4, 4, 1), 0, '中心子不计入自己的八邻域');
      });
    });

    t('[n8] 落空点后返回数字', function () {
      withMode('n8', function () {
        const st = MG.createState({ startStones: false });
        st.board[3][3] = 2;
        st.board[4][4] = 1;
        st.turn = 1;
        const res = MG.applyMove(st, 4, 3);
        eq(res.status, 'ok', '状态');
        eq(res.number, 1, '数字');
      });
    });

    t('[n8] 提子后实时数字只计剩余邻域', function () {
      withMode('n8', function () {
        const st = MG.createState({ startStones: false });
        st.board[0][1] = 2;
        st.board[0][2] = 1;
        st.board[1][1] = 1;
        st.turn = 1;
        const res = MG.applyMove(st, 0, 0);
        eq(res.status, 'ok', '状态');
        eq(res.captured, 1, '提子数');
        eq(st.board[0][1], 0, '白子已被提');
        eq(res.number, 0, '被提子不计入实时数字');
      });
    });

    t('[n8] 落子成功后记录线索，数字实时计算', function () {
      withMode('n8', function () {
        const st = MG.createState({ startStones: false });
        st.board[3][3] = 2;
        st.board[4][4] = 1;
        st.turn = 1;
        MG.applyMove(st, 4, 3);
        eq(st.clues.length, 1, '线索数');
        eq(st.clues[0].player, 1, '线索归属');
        eq(st.clues[0].move, 1, '线索手数');
        const cl = MG.clueOf(st, 4, 3);
        ok(cl && cl.number === 1, 'clueOf 返回实时数字');
      });
    });

    t('[n8] 斜角落子计入八邻域，己方数字实时 +1', function () {
      withMode('n8', function () {
        const st = MG.createState({ startStones: false });
        st.board[4][4] = 1;
        st.board[3][3] = 2;
        st.clues.push({ r: 4, c: 4, player: 1, move: 1 });
        eq(MG.clueOf(st, 4, 4).number, 1, '初始斜角一白子计入');
        st.turn = 2;
        const res = MG.applyMove(st, 3, 4);
        eq(res.status, 'ok', '白落正交邻点');
        eq(MG.clueOf(st, 4, 4).number, 2, '新增后为 2');
      });
    });

    /* ---------- 口径切换 ---------- */

    t('对局中切换口径：既有线索按新模式实时重算', function () {
      const st = MG.createState({ startStones: false });
      MG.CFG.clueMode = 'n4';
      st.board[4][4] = 1;
      st.board[3][3] = 2; // 斜角对方子
      st.clues.push({ r: 4, c: 4, player: 1, move: 1 });
      eq(MG.clueOf(st, 4, 4).number, 0, 'n4 下斜角不计 → 0');
      MG.CFG.clueMode = 'n8';
      eq(MG.clueOf(st, 4, 4).number, 1, '切 n8 后斜角计入 → 1');
      MG.CFG.clueMode = 'n4';
      eq(MG.clueOf(st, 4, 4).number, 0, '切回 n4 → 0');
    });

    return out;
  }

  MG.runTests = runTests;
})(typeof window !== 'undefined' ? window : globalThis);
