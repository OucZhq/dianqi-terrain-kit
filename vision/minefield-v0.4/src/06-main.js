/* ===== 06-main.js · 启动 ===== */
(function (global) {
  'use strict';

  function start() {
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', function () { global.MG.boot(); });
    } else {
      global.MG.boot();
    }
  }

  start();
})(typeof window !== 'undefined' ? window : globalThis);
