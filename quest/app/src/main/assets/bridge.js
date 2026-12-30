(() => {
  if (window.QuestBridge) return;
  let scale = window.QuestHost ? QuestHost.renderScale() : 1;
  Object.defineProperty(window, 'devicePixelRatio', { get: () => scale, configurable: true });
  const log = console.log;
  console.log = (...a) => {
    if (typeof a[0] === 'string' && a[0].includes('Start the Game')) {
      if (window.QuestHost) QuestHost.onWorld();
      installMods();
    }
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
  const PAN = 2, walking = {};
  let saving = false;

  const key = (type, k, code, keyCode) => {
    const e = new KeyboardEvent(type, { key: k, code, bubbles: true, cancelable: true });
    Object.defineProperty(e, 'keyCode', { get: () => keyCode });
    Object.defineProperty(e, 'which', { get: () => keyCode });
    Object.defineProperty(e, 'charCode', { get: () => (type === 'keypress' ? keyCode : 0) });
    (canvas() || window).dispatchEvent(e);
  };

  // Unity samples input once per frame, so steps are spaced by frames: a timer can fit a whole press inside one slow frame.
  const steps = list => {
    let n = 0;
    const next = () => {
      if (++n % 3 === 0) { const f = list.shift(); if (f) f(); }
      if (list.length) requestAnimationFrame(next);
    };
    requestAnimationFrame(next);
  };

  // The game's buttons ignore a press held for more than a moment, and pinches are slow. So unless a power is being
  // painted with, a press waits: letting go makes it a one-frame click, moving away makes it a drag.
  const TOOLBAR = 0.79, DRAG = 0.015;
  let waiting = null;
  const click = () => requestAnimationFrame(() => { press(0); requestAnimationFrame(() => release(0)); });

  // Held any longer than a frame, the right button counts as dragging the camera.
  const rightClick = () => steps([() => { press(2); requestAnimationFrame(() => release(2)); }]);

  window.QuestBridge = {
    move(u, v) {
      if (panning) return;
      if (waiting) {
        if (Math.hypot(u - waiting[0], v - waiting[1]) < DRAG) return;
        waiting = null;
        press(0);
      }
      place(u, v);
      mouse('mousemove', 0);
    },
    down(u, v) {
      if (panning) return;
      place(u, v);
      mouse('mousemove', 0);
      if (v < TOOLBAR && QuestWorld.holding()) press(0);
      else waiting = [u, v];
    },
    up() {
      if (waiting) { waiting = null; click(); } else release(0);
    },
    panStart() {
      waiting = null;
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
    tap(k, code, keyCode) {
      canvas().focus();
      key('keydown', k, code, keyCode);
      if (k.length === 1) key('keypress', k, code, k.charCodeAt(0));
      steps([() => {}, () => key('keyup', k, code, keyCode)]);
    },
    type(ch) {
      const up = ch.toUpperCase();
      const code = /[A-Z]/.test(up) ? 'Key' + up : /[0-9]/.test(ch) ? 'Digit' + ch : ch === ' ' ? 'Space' : '';
      this.tap(ch, code, up.charCodeAt(0));
    },
    setScale(q) { scale = q; window.dispatchEvent(new Event('resize')); },
    cancel() { waiting = null; release(0); release(PAN); panning = false; },
    /** Right click: inspects whatever is under it, or puts the held power away. */
    alt(u, v) {
      if (u !== undefined) place(u, v);
      release(0);
      mouse('mousemove', 0);
      rightClick();
    },
    /** Puts any held power away and clicks the creature here, or presses the key that follows or possesses it. */
    pick(u, v, mode) {
      release(0);
      place(u, v);
      mouse('mousemove', 0);
      if (mode === 'follow') steps([() => this.tap('f', 'KeyF', 70)]);
      else if (mode === 'possess') steps([() => this.tap('g', 'KeyG', 71)]);
      else {
        // A held power would hit the creature, so it has to be gone before the click lands.
        const pick = () => { if (!QuestWorld.holding()) click(); };
        if (!QuestWorld.holding()) return pick();
        this.tap('Escape', 'Escape', 27);
        steps([() => {}, () => {}, () => {}, pick]);
      }
    },
    /** Wheel with a key held, which is how the game changes speed (Ctrl) and brush (Alt). */
    modWheel(k, code, keyCode, notches) {
      canvas().focus();
      // Over the toolbar the wheel would scroll the toolbar instead.
      place(0.5, 0.4);
      mouse('mousemove', 0);
      steps([() => key('keydown', k, code, keyCode), () => this.zoom(Math.sign(notches)), () => key('keyup', k, code, keyCode)]);
    },
    /** Holds WASD to match a direction, for walking a possessed creature. Zero lets go. */
    walk(dx, dy) {
      const want = { w: dy > 0.3, s: dy < -0.3, a: dx < -0.3, d: dx > 0.3 };
      for (const k in want) if (want[k] !== !!walking[k]) {
        walking[k] = want[k];
        key(want[k] ? 'keydown' : 'keyup', k, 'Key' + k.toUpperCase(), k.toUpperCase().charCodeAt(0));
      }
    },
    save(then) {
      if (!window.FS || saving) return;
      saving = true;
      try { FS.syncfs(false, () => { saving = false; then && then(); }); } catch (_) { saving = false; }
    }
  };

  // The page only stores files when asked. Without this, a crash or a flat battery loses the world.
  setInterval(() => QuestBridge.save(), 20000);

  const installMods = async () => {
    const list = window.QuestHost && QuestHost.mods ? JSON.parse(QuestHost.mods()) : [];
    const known = JSON.parse(localStorage.getItem('godhand.mods') || '[]');
    const fresh = list.find(m => !known.includes(m));
    if (!fresh || !window.__wbHandleModFiles) return;
    const name = fresh.replace(/#\d+$/, '');
    const data = await (await fetch('/mods/' + encodeURIComponent(name))).blob();
    localStorage.setItem('godhand.mods', JSON.stringify([...known, fresh]));
    await window.__wbHandleModFiles([new File([data], name)]);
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
