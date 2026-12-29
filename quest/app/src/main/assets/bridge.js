(() => {
  if (window.QuestBridge) return;
  let scale = window.QuestHost ? QuestHost.renderScale() : 1;
  Object.defineProperty(window, 'devicePixelRatio', { get: () => scale, configurable: true });
  const log = console.log;
  console.log = (...a) => {
    if (typeof a[0] === 'string' && a[0].includes('Start the Game') && window.QuestHost) QuestHost.onWorld();
    log.apply(console, a);
  };
  const canvas = () => document.getElementById('unity-canvas');
  const BIT = [1, 4, 2];
  let held = 0, x = 0, y = 0, panning = false, wheelRest = 0;

  const mouse = (type, button) => {
    const c = canvas();
    if (!c) return;
    c.dispatchEvent(new MouseEvent(type, {
      bubbles: true, cancelable: true, view: window,
      clientX: x, clientY: y, screenX: x, screenY: y, button, buttons: held
    }));
  };
  const place = (u, v) => {
    const r = canvas().getBoundingClientRect();
    x = r.left + Math.min(Math.max(u, 0), 1) * (r.width - 1);
    y = r.top + Math.min(Math.max(v, 0), 1) * (r.height - 1);
  };
  const press = b => { if (!(held & BIT[b])) { held |= BIT[b]; mouse('mousedown', b); } };
  const release = b => { if (held & BIT[b]) { held &= ~BIT[b]; mouse('mouseup', b); } };
  const PAN = 2;

  const key = (type, k, code, keyCode) => {
    const e = new KeyboardEvent(type, { key: k, code, bubbles: true, cancelable: true });
    Object.defineProperty(e, 'keyCode', { get: () => keyCode });
    Object.defineProperty(e, 'which', { get: () => keyCode });
    Object.defineProperty(e, 'charCode', { get: () => (type === 'keypress' ? keyCode : 0) });
    (canvas() || window).dispatchEvent(e);
  };

  window.QuestBridge = {
    move(u, v) { if (panning) return; place(u, v); mouse('mousemove', 0); },
    down(u, v) { if (panning) return; place(u, v); mouse('mousemove', 0); press(0); },
    up() { release(0); },
    panStart() {
      release(0);
      panning = true;
      place(0.5, 0.4);
      mouse('mousemove', 0);
      press(PAN);
    },
    // Deltas are fractions of the screen. Near an edge the drag is re-anchored so panning never runs out of room.
    panBy(du, dv) {
      if (!panning) return;
      const r = canvas().getBoundingClientRect();
      const nx = x + du * r.width, ny = y + dv * r.height;
      if (nx < r.left + 40 || nx > r.right - 40 || ny < r.top + 40 || ny > r.bottom - r.height * 0.25) {
        release(PAN);
        place(0.5, 0.4);
        mouse('mousemove', 0);
        press(PAN);
        return;
      }
      x = nx; y = ny;
      mouse('mousemove', 0);
    },
    // One complete camera drag, spread over frames because the game samples input once per frame.
    drag(du, dv) {
      const r = canvas().getBoundingClientRect();
      release(0);
      place(0.5, 0.4);
      mouse('mousemove', 0);
      press(PAN);
      const frames = [() => { x += du * r.width / 2; y += dv * r.height / 2; mouse('mousemove', 0); },
        () => { x += du * r.width / 2; y += dv * r.height / 2; mouse('mousemove', 0); }, () => {}, () => release(PAN)];
      const next = () => { const f = frames.shift(); if (f) { f(); requestAnimationFrame(next); } };
      requestAnimationFrame(next);
    },
    panEnd() { if (panning) { release(PAN); panning = false; } },
    zoom(notches) {
      wheelRest += notches;
      const whole = Math.trunc(wheelRest);
      if (!whole) return;
      wheelRest -= whole;
      const c = canvas();
      for (let i = 0; i < Math.min(Math.abs(whole), 6); i++) {
        c.dispatchEvent(new WheelEvent('wheel', {
          bubbles: true, cancelable: true, view: window,
          clientX: x, clientY: y, deltaY: whole > 0 ? -120 : 120
        }));
      }
    },
    // Unity samples input once per frame, so the key stays down for several frames.
    tap(k, code, keyCode) {
      canvas().focus();
      key('keydown', k, code, keyCode);
      if (k.length === 1) key('keypress', k, code, k.charCodeAt(0));
      setTimeout(() => key('keyup', k, code, keyCode), 90);
    },
    type(ch) {
      const up = ch.toUpperCase();
      const code = /[A-Z]/.test(up) ? 'Key' + up : /[0-9]/.test(ch) ? 'Digit' + ch : ch === ' ' ? 'Space' : '';
      this.tap(ch, code, up.charCodeAt(0));
    },
    setScale(q) { scale = q; window.dispatchEvent(new Event('resize')); },
    cancel() { release(0); release(PAN); panning = false; },
    save() { try { window.FS && FS.syncfs(false, () => {}); } catch (_) {} }
  };

  const style = document.createElement('style');
  style.textContent = '.hud-controls,#fps-meter{display:none!important}';
  document.head.appendChild(style);

  const boot = setInterval(() => {
    const o = document.getElementById('start-overlay');
    if (o && getComputedStyle(o).display === 'flex') {
      clearInterval(boot);
      document.getElementById('btn-start-play').click();
    }
  }, 200);
})();
