/* ===== 03-render.js · Canvas 渲染 ===== */
(function (global) {
  'use strict';

  const MG = global.MG;
  const SIZE = MG.SIZE;

  function roundRect(ctx, x, y, w, h, r) {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
  }

  function drawStone(ctx, x, y, color, radius) {
    ctx.save();
    ctx.beginPath();
    ctx.arc(x, y + radius * 0.14, radius, 0, Math.PI * 2);
    ctx.fillStyle = 'rgba(0,0,0,0.3)';
    ctx.fill();

    const g = ctx.createRadialGradient(
      x - radius * 0.34, y - radius * 0.4, radius * 0.08,
      x, y, radius * 1.06
    );
    if (color === 1) {
      g.addColorStop(0, '#4d5566');
      g.addColorStop(0.42, '#242a35');
      g.addColorStop(1, '#0a0d12');
    } else {
      g.addColorStop(0, '#ffffff');
      g.addColorStop(0.58, '#f1eee5');
      g.addColorStop(1, '#cbc5b5');
    }
    ctx.beginPath();
    ctx.arc(x, y, radius, 0, Math.PI * 2);
    ctx.fillStyle = g;
    ctx.fill();

    ctx.beginPath();
    ctx.arc(x, y, radius, 0, Math.PI * 2);
    ctx.strokeStyle = color === 1 ? 'rgba(90,100,120,0.35)' : 'rgba(150,143,125,0.5)';
    ctx.lineWidth = 1;
    ctx.stroke();
    ctx.restore();
  }

  function drawBadge(ctx, x, y, num, color, cell) {
    const r = cell * 0.225;
    ctx.save();
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fillStyle = color === 1 ? 'rgba(243,247,255,0.94)' : 'rgba(18,22,29,0.9)';
    ctx.fill();
    ctx.fillStyle = color === 1 ? '#0d131c' : '#eef4ff';
    ctx.font = '650 ' + Math.max(9, cell * 0.27) + 'px system-ui,-apple-system,sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(String(num), x, y + cell * 0.008);
    ctx.restore();
  }

  let fogLayer = null;
  let fogKey = '';

  function buildFog(state, viewPlayer, cssW, dpr, cell, px, py) {
    const key = viewPlayer + '|' + MG.boardHash(state.board) + '|' +
      state.discovered[viewPlayer].size + '|' + Math.round(cssW) + '|' + dpr;
    if (fogLayer && fogKey === key) return fogLayer;

    const cv = document.createElement('canvas');
    cv.width = Math.round(cssW * dpr);
    cv.height = Math.round(cssW * dpr);
    const fc = cv.getContext('2d');
    fc.setTransform(dpr, 0, 0, dpr, 0, 0);
    fc.fillStyle = 'rgba(8,11,16,0.84)';
    fc.fillRect(0, 0, cssW, cssW);
    fc.globalCompositeOperation = 'destination-out';

    const radius = cell * 0.6;
    for (let r = 0; r < SIZE; r++) {
      for (let c = 0; c < SIZE; c++) {
        if (!MG.visibleTo(state, viewPlayer, r, c)) continue;
        const g = fc.createRadialGradient(px(c), py(r), 0, px(c), py(r), radius);
        g.addColorStop(0, 'rgba(0,0,0,0.97)');
        g.addColorStop(0.55, 'rgba(0,0,0,0.9)');
        g.addColorStop(0.8, 'rgba(0,0,0,0.45)');
        g.addColorStop(1, 'rgba(0,0,0,0)');
        fc.fillStyle = g;
        fc.beginPath();
        fc.arc(px(c), py(r), radius, 0, Math.PI * 2);
        fc.fill();
      }
    }

    fogLayer = cv;
    fogKey = key;
    return cv;
  }

  function render(canvas, state, viewPlayer, opts) {
    opts = opts || {};
    const dpr = Math.min(global.devicePixelRatio || 1, 2);
    const cssW = Math.max(240, canvas.clientWidth || 720);
    const want = Math.round(cssW * dpr);
    if (canvas.width !== want || canvas.height !== want) {
      canvas.width = want;
      canvas.height = want;
    }

    const ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, cssW, cssW);

    const pad = cssW * 0.078;
    const span = cssW - pad * 2;
    const cell = span / (SIZE - 1);
    const stoneR = cell * 0.43;

    function px(c) { return pad + c * cell; }
    function py(r) { return pad + r * cell; }

    const god = !!opts.god || state.revealed;
    const clean = !!state.revealed;

    ctx.save();
    roundRect(ctx, 0, 0, cssW, cssW, cssW * 0.022);
    ctx.clip();

    const bg = ctx.createLinearGradient(0, 0, cssW, cssW);
    bg.addColorStop(0, '#d3ac73');
    bg.addColorStop(0.55, '#c39c62');
    bg.addColorStop(1, '#b0884f');
    ctx.fillStyle = bg;
    ctx.fillRect(0, 0, cssW, cssW);

    ctx.strokeStyle = 'rgba(92,64,30,0.58)';
    ctx.lineWidth = Math.max(1, cell * 0.012);
    for (let i = 0; i < SIZE; i++) {
      ctx.beginPath(); ctx.moveTo(px(0), py(i)); ctx.lineTo(px(SIZE - 1), py(i)); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(px(i), py(0)); ctx.lineTo(px(i), py(SIZE - 1)); ctx.stroke();
    }

    const stars = [[2, 2], [2, 6], [6, 2], [6, 6], [4, 4]];
    ctx.fillStyle = 'rgba(74,48,20,0.85)';
    for (let i = 0; i < stars.length; i++) {
      ctx.beginPath();
      ctx.arc(px(stars[i][1]), py(stars[i][0]), Math.max(2, cell * 0.055), 0, Math.PI * 2);
      ctx.fill();
    }

    if (!god) {
      const fogCv = buildFog(state, viewPlayer, cssW, dpr, cell, px, py);
      ctx.drawImage(fogCv, 0, 0, cssW, cssW);
    }

    for (let r = 0; r < SIZE; r++) {
      for (let c = 0; c < SIZE; c++) {
        const v = state.board[r][c];
        if (!v) continue;
        if (!god && !MG.visibleTo(state, viewPlayer, r, c)) continue;
        drawStone(ctx, px(c), py(r), v, stoneR);
      }
    }

    if (!clean) {
      for (let r = 0; r < SIZE; r++) {
        for (let c = 0; c < SIZE; c++) {
          if (state.board[r][c] !== viewPlayer) continue;
          if (!MG.visibleTo(state, viewPlayer, r, c)) continue;
          const cl = MG.clueOf(state, r, c);
          if (cl) drawBadge(ctx, px(c), py(r), cl.number, viewPlayer, cell);
        }
      }

      for (let r = 0; r < SIZE; r++) {
        for (let c = 0; c < SIZE; c++) {
          if (state.board[r][c] !== MG.other(viewPlayer)) continue;
          if (!MG.visibleTo(state, viewPlayer, r, c)) continue;
          ctx.beginPath();
          ctx.arc(px(c) + cell * 0.3, py(r) + cell * 0.3, Math.max(1.6, cell * 0.075), 0, Math.PI * 2);
          ctx.fillStyle = 'rgba(90,209,165,0.95)';
          ctx.fill();
        }
      }

      const lm = state.lastMove;
      if (lm && lm.r != null && MG.visibleTo(state, viewPlayer, lm.r, lm.c)) {
        ctx.beginPath();
        ctx.arc(px(lm.c), py(lm.r), cell * 0.47, 0, Math.PI * 2);
        ctx.strokeStyle = 'rgba(90,209,165,0.7)';
        ctx.lineWidth = Math.max(1.4, cell * 0.028);
        ctx.stroke();
      }
    }

    if (opts.hover && !state.over && !state.revealed) {
      const hr = opts.hover.r, hc = opts.hover.c;
      const own = state.board[hr][hc] === viewPlayer;
      ctx.beginPath();
      ctx.arc(px(hc), py(hr), cell * 0.4, 0, Math.PI * 2);
      ctx.strokeStyle = own ? 'rgba(232,101,90,0.7)' : 'rgba(255,255,255,0.4)';
      ctx.lineWidth = Math.max(1, cell * 0.022);
      ctx.stroke();
    }

    ctx.restore();

    ctx.fillStyle = 'rgba(206,216,231,0.5)';
    ctx.font = '500 ' + Math.max(9, cell * 0.2) + 'px system-ui,-apple-system,sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    for (let c = 0; c < SIZE; c++) ctx.fillText(MG.colLabel(c), px(c), py(0) - pad * 0.52);
    ctx.textAlign = 'right';
    for (let r = 0; r < SIZE; r++) ctx.fillText(String(r), px(0) - pad * 0.46, py(r));
  }

  function hitTest(canvas, clientX, clientY) {
    const rect = canvas.getBoundingClientRect();
    const cssW = rect.width;
    const pad = cssW * 0.078;
    const span = cssW - pad * 2;
    const cell = span / (SIZE - 1);
    const x = clientX - rect.left;
    const y = clientY - rect.top;
    const c = Math.round((x - pad) / cell);
    const r = Math.round((y - pad) / cell);
    if (r < 0 || r >= SIZE || c < 0 || c >= SIZE) return null;
    const dx = x - (pad + c * cell);
    const dy = y - (pad + r * cell);
    if (Math.sqrt(dx * dx + dy * dy) > cell * 0.62) return null;
    return { r: r, c: c };
  }

  global.MG.render = render;
  global.MG.hitTest = hitTest;
})(typeof window !== 'undefined' ? window : globalThis);
