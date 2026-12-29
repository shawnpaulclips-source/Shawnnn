/* Reads the live world out of the game's memory. Offsets come from this build's IL2CPP metadata (0.50.6). */
(() => {
  if (window.QuestWorld) return;
  const MAP = { tiles: 0x40, buildings: 0x9c, units: 0xa0, moveCamera: 0x1d4 };
  const TILE = { type: 0x10, data: 0x50, burned: 0x18, x: 0x88, y: 0x8c, building: 0xcc, right: 0x74 };
  const TYPE = { liquid: 0x9c, color: 0x104, layer: 0x7c };
  const SIM = { alive: 0x08, height: 0x10, tile: 0x14, pos: 0x18, scale: 0x20, kingdom: 0x3c };
  const BUILDING = { colorAsset: 0x7c, asset: 0x88, kind: 0x94, flora: 0x1fc, floraSize: 0x1ec };
  const ACTOR = { asset: 0x148, size: 0x90, colorKey: 0x34 };
  const ARRAY = { length: 12, items: 16 };

  let buf = null, I, F, B, map = 0, colorClass = 0;
  const views = () => {
    const h = typeof unityInstance !== 'undefined' && unityInstance && unityInstance.Module.HEAPU8;
    if (!h) return false;
    if (h.buffer !== buf) {
      buf = h.buffer;
      I = new Int32Array(buf); F = new Float32Array(buf); B = new Uint8Array(buf);
    }
    return true;
  };
  const ok = p => p > 1024 && p < B.length - 1024 && !(p & 3);
  const at = p => I[p >> 2];
  const tileList = () => {
    const a = at(map + MAP.tiles);
    if (!ok(a)) return 0;
    const n = at(a + ARRAY.length);
    if (n < 4096 || n > 4e6 || n & 4095) return 0;
    const t = at(a + ARRAY.items);
    return ok(t) && at(t + TILE.x) === 0 && at(t + TILE.y) === 0 && at(t + TILE.right) === at(a + ARRAY.items + 4) ? a : 0;
  };

  // One full scan finds the tile array, then the MapBox that owns it. After that every read is a few pointer hops.
  const locate = () => {
    const n = I.length - 64;
    let array = 0;
    for (let i = 4; i < n; i++) {
      const len = I[i + 3];
      if (len < 4096 || len > 4e6 || len & 4095 || I[i + 2] !== 0) continue;
      const a = I[i + 4], c = I[i + 5];
      if (ok(a) && ok(c) && at(a) === at(c) && at(a + TILE.x) === 0 && at(a + TILE.y) === 0 &&
          at(c + TILE.x) === 1 && at(c + TILE.y) === 0 && at(a + TILE.right) === c) { array = i * 4; break; }
    }
    if (!array) return false;
    for (let i = 16; i < n; i++) {
      if (I[i] !== array) continue;
      map = i * 4 - MAP.tiles;
      const cam = at(map + MAP.moveCamera), units = at(map + MAP.units);
      if (ok(cam) && ok(units) && ok(at(map + MAP.buildings)) && ok(at(cam))) return true;
    }
    map = 0;
    return false;
  };

  let lastScan = -1e9;
  const ready = () => {
    if (!views()) return false;
    if (map && tileList()) return true;
    map = 0;
    if (performance.now() - lastScan < 3000) return false;
    lastScan = performance.now();
    return locate();
  };

  const size = () => {
    const a = tileList(), n = at(a + ARRAY.length), last = at(a + ARRAY.items + 4 * (n - 1));
    return [at(last + TILE.x) + 1, at(last + TILE.y) + 1];
  };

  // Managers keep their objects in a Dictionary<long, T>: 24-byte entries with the object pointer at +16.
  const each = (field, visit) => {
    const m = at(map + MAP[field]);
    const dict = ok(m) ? at(m + 0x10) : 0, entries = ok(dict) ? at(dict + 0x0c) : 0;
    if (!ok(entries)) return;
    const n = Math.min(at(dict + 0x10), at(entries + ARRAY.length));
    for (let i = 0, p = entries + ARRAY.items + 16; i < n; i++, p += 24) {
      const o = at(p);
      if (ok(o) && B[o + SIM.alive] && visit(o) === false) return;
    }
  };

  const rgb = (c, out, o) => { out[o] = c & 255; out[o + 1] = c >> 8 & 255; out[o + 2] = c >> 16 & 255; };
  const kingdomColor = k => {
    if (!ok(k) || !colorClass) return 0;
    for (let o = 0x10; o < 0xc0; o += 4) {
      const p = at(k + o);
      if (ok(p) && at(p) === colorClass) return at(p + ACTOR.colorKey);
    }
    return 0;
  };

  window.QuestWorld = {
    ready,
    size: () => ready() ? size() : null,

    /** n*n cells from (x0,y0), step tiles each: height, r, g, b, flags. Bit 0 is liquid, bit 1 is off the map. */
    terrain(x0, y0, step, n) {
      const out = new Uint8Array(n * n * 5), [w, h] = size(), items = tileList() + ARRAY.items;
      for (let j = 0, o = 0; j < n; j++) for (let i = 0; i < n; i++, o += 5) {
        const x = x0 + i * step, y = y0 + j * step;
        if (x < 0 || y < 0 || x >= w || y >= h) { out[o + 4] = 2; continue; }
        const t = at(items + 4 * (y * w + x)), ty = at(t + TILE.type), d = at(t + TILE.data);
        if (!ok(ty) || !ok(d)) { out[o + 4] = 2; continue; }
        out[o] = Math.max(0, Math.min(255, at(d + 12)));
        rgb(at(ty + TYPE.color), out, o + 1);
        const burned = at(t + TILE.burned);
        if (burned > 0) for (let c = 1; c < 4; c++) out[o + c] *= 1 - Math.min(burned, 15) / 30;
        out[o + 4] = B[ty + TYPE.liquid] ? 1 : 0;
      }
      return out;
    },

    /** Buildings and plants in the region: [x, y, lift, kind, size, colour] each, with kind from BuildingType. */
    buildings(x0, y0, x1, y1, limit) {
      const out = [];
      each('buildings', b => {
        const x = F[(b + SIM.pos) >> 2], y = F[(b + SIM.pos + 4) >> 2], a = at(b + BUILDING.asset);
        const ca = at(b + BUILDING.colorAsset);
        if (ok(ca)) colorClass = at(ca);
        if (!(x >= x0 && x < x1 && y >= y0 && y < y1) || !ok(a)) return true;
        out.push(x, y, 0, at(a + BUILDING.kind), at(a + BUILDING.floraSize), ok(ca) ? at(ca + ACTOR.colorKey) & 0xffffff : 0);
        return out.length < limit * 6;
      });
      return out;
    },

    /** Creatures in the region, same layout, with kind 100 and size from ActorSize. */
    units(x0, y0, x1, y1, limit) {
      const out = [];
      each('units', u => {
        const x = F[(u + SIM.pos) >> 2], y = F[(u + SIM.pos + 4) >> 2], a = at(u + ACTOR.asset);
        if (!(x >= x0 && x < x1 && y >= y0 && y < y1)) return true;
        out.push(x, y, F[(u + SIM.height) >> 2], 100, ok(a) ? at(a + ACTOR.size) : 7, kingdomColor(at(u + SIM.kingdom)) & 0xffffff);
        return out.length < limit * 6;
      });
      return out;
    },

    /** World rectangle the game's own camera is showing: [x, y, width, height]. */
    view() {
      const c = (at(map + MAP.moveCamera) + 0x98) >> 2;
      return [F[c], F[c + 1], F[c + 2], F[c + 3]];
    },

    /** Screen position (0..1) of a tile's centre in the game view. */
    toScreen(x, y) {
      const [vx, vy, vw, vh] = this.view();
      return [(x + 0.5 - vx) / vw, 1 - (y + 0.5 - vy) / vh];
    }
  };

  const pack = bytes => {
    let s = '';
    for (let i = 0; i < bytes.length; i += 8192) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 8192));
    return btoa(s);
  };
  const hash = b => { let h = 5381; for (let i = 0; i < b.length; i++) h = (h * 33 ^ b[i]) | 0; return h; };

  let region = null, version = 0, sent = {}, timer = 0, beat = 0;
  const stream = () => {
    if (!region || !ready()) return;
    const W = QuestWorld, { x0, y0, step, n } = region, x1 = x0 + n * step, y1 = y0 + n * step, tag = [version, x0, y0, step, n];
    const push = (name, bytes, always) => {
      const h = hash(bytes) ^ version;
      if (!always && sent[name] === h) return;
      sent[name] = h;
      QuestHost[name](pack(bytes), x0, y0, step, n);
    };
    const floats = a => new Uint8Array(new Float32Array(a).buffer);
    if (beat % 3 === 0) push('onTerrain', W.terrain(x0, y0, step, n));
    if (beat % 8 === 0 || sent.v !== version) push('onBuildings', floats(W.buildings(x0, y0, x1, y1, 6000)));
    push('onUnits', floats(W.units(x0, y0, x1, y1, 3000)));
    sent.v = version;
    beat++;
  };
  /** Starts sending the region to the headset. Pass n = 0 to stop. */
  QuestWorld.watch = (x0, y0, step, n) => {
    region = n ? { x0, y0, step, n } : null;
    version++;
    beat = 0;
    if (region && !timer) timer = setInterval(stream, 66);
    if (!region && timer) { clearInterval(timer); timer = 0; }
    stream();
  };

  // Tile aiming: put the game's cursor on a tile, first dragging the game's camera there if the tile is out of view
  // or hidden behind the toolbar.
  // Loading or generating a world replaces the map, so its size is reported whenever it changes.
  let known = '';
  setInterval(() => {
    if (!window.QuestHost || !QuestHost.onSize || !ready()) return;
    const [w, h] = size();
    if (known !== w + 'x' + h) { known = w + 'x' + h; QuestHost.onSize(w, h); }
  }, 1000);

  let aim = null, wait = 0, tries = 0, seen = null;
  const steer = () => {
    if (!aim) return;
    requestAnimationFrame(steer);
    if (wait-- > 0 || !ready()) return;
    const q = QuestBridge, now = QuestWorld.view(), before = seen;
    seen = now;
    // The camera eases to a stop and springs back from the map's edges. Acting mid-move would hit the wrong tile.
    if (!before || now.some((k, i) => Math.abs(k - before[i]) > 0.25)) {
      if (aim.down) { q.up(); aim.down = false; }
      wait = 1;
      return;
    }
    const [u, v] = QuestWorld.toScreen(aim.x, aim.y);
    if (u > 0.02 && u < 0.98 && v > 0.03 && v < 0.79) {
      tries = 0;
      if (aim.press) { q.down(u, v); aim.down = true; } else q.move(u, v);
      if (aim.lift) { q.up(); aim = null; return; }
      if (aim.press && aim.release) { aim.lift = true; wait = 3; return; }
      if (!aim.press) aim = null;
      else wait = 1;
      return;
    }
    if (++tries > 16) { q.cancel(); aim = null; tries = 0; return; }
    q.up();
    aim.down = false;
    // Tiles by the map's lower edge stay under the toolbar however far the camera moves, unless it is closer in.
    if (tries % 3 === 0) { q.move(0.5, 0.4); q.zoom(2); wait = 8; return; }
    const lim = d => Math.max(-0.35, Math.min(0.35, d));
    q.drag(lim(0.5 - u), lim(0.4 - v));
    wait = 8;
  };
  const target = next => { const idle = !aim; aim = next; if (idle) { wait = 0; tries = 0; seen = null; steer(); } };
  QuestWorld.hover = (x, y) => { if (!aim || !aim.press) target({ x, y }); };
  QuestWorld.press = (x, y) => {
    if (aim && aim.press && !aim.release) { aim.x = x; aim.y = y; } else target({ x, y, press: true });
  };
  QuestWorld.busy = () => !!aim;
  QuestWorld.release = () => { if (aim && aim.press) aim.release = true; else QuestBridge.up(); };
})();
