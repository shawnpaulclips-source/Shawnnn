/* Reads the live world out of the game's memory. Offsets come from this build's IL2CPP metadata (0.50.6). */
(() => {
  if (window.QuestWorld) return;
  const MAP = { tiles: 0x40, buildings: 0x9c, units: 0xa0, moveCamera: 0x1d4, projectiles: 0x54, effects: 0xc0, drops: 0xc4 };
  const TILE = { type: 0x10, data: 0x50, burned: 0x18, x: 0x88, y: 0x8c, building: 0xcc, right: 0x74, zone: 0xc4 };
  const TYPE = { liquid: 0x9c, color: 0x104, layer: 0x7c };
  const SIM = { alive: 0x08, height: 0x10, tile: 0x14, pos: 0x18, scale: 0x20, kingdom: 0x3c };
  const BUILDING = { colorAsset: 0x7c, asset: 0x88, kind: 0x94, flora: 0x1fc, floraSize: 0x1ec };
  const ACTOR = { asset: 0x148, colorKey: 0x34, data: 0x13c, next: 0x14c, moving: 0x17c, wet: 0x17e, flip: 0x254, animation: 0x2a0 };
  // PhenotypeAsset colours by index, four shades each as BBGGRR.
  const SKINS = {
    1: 'f4f9ffeaeef9dfe4f2d5d9ec', 2: 'bad6f5bbd1f4bdcbf4bec6f3', 3: '6d96c56687c36077c25968c0', 4: '3c5a7c384e70354365313759',
    5: '2a374626304022283a1e2134', 6: '90bae96a87ad4454701e2134', 7: '484ddb4343bc3e389e392e7f', 8: '8ee1ff7ac4e365a8c7518bab',
    9: '61b39d53937f467360385342', 10: 'c7c17fada16794814f7a6137', 11: 'd59fc2c486a0b36d7ea2545c', 12: 'c0afffb590f0aa72e09f53d1',
    13: 'fafafae1e1e1c9c9c9b0b0b0', 14: 'bbbbbb9d9d9d7e7e7e606060', 15: '7a7a7a6666665252523e3e3e', 16: '9a9aff7272ff4a4aff2222ff',
    17: '91c1ff68a7ff3f8dff1673ff', 18: 'a3ebff77e1ff4bd8ff1fceff', 19: 'a0ffc579f38d53e6542cda1c', 20: 'e0ffa3ccf371b8e83fa4dc0d',
    21: 'ffe3a8ffce79ffb94bffa41c', 22: 'ffb7d6fb90b4f76993f34271', 23: 'ffb9f3f496e1e872d0dd4fbe', 24: 'e3b6ffd899ffcd7cffc25fff',
    25: 'bcafffa790ff9372ff7e53ff', 26: '2d2dec2525bd1c1c8e14145f', 27: '167bff1263cd0f4c9b0b3469', 28: '1ac6ff17a5dd1485ba116498',
    29: '27c77221a55a1c824216602a', 30: 'a5de1f8bb61a718d1457650f', 31: 'eb8221ca681da84e1a873416', 32: 'df476fbc385b982946751a32',
    33: 'e141a3b635858a28675f1c49', 34: 'e74ef8bc3fc7903196652265', 35: '8856f37347c75e389b49296f', 36: '2effcb2afa8d27f54e23f010',
    37: 'd0d877c2b862b3994ca57937', 38: '854d78765e62676e4c587f36', 39: '3d800336931130a52029b82e', 40: 'f5eee8f0dfccecd1b1e7c295',
    41: '2bb5ff339bef3b80e04366d0', 42: '87797e7b616c6e495a623148', 43: '0051ff0e36ff1d1bff2b00ff', 44: '27dbff30e4e938eed341f7bd',
    45: 'abc0d384adc95e99c03786b6', 46: 'ceff1cdee01aefc017ffa115', 47: '8c65ffb265f0d966e0ff66d1', 48: '28305322243f1b182a150c16',
    49: '2a589d29488229386728284c', 50: '782cf15d57f64181fa26acff', 51: '5b34344a2e2e3a2828292222', 52: '95c6249b934ca16175a72e9d'
  };
  const ARRAY = { length: 12, items: 16 };

  let buf = null, I, F, B, map = 0;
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

  const names = new Map();
  const className = o => {
    const k = ok(o) ? at(o) : 0;
    if (!ok(k)) return '';
    if (!names.has(k)) {
      let s = '';
      const c = at(k + 8);
      if (c > 1024 && c < B.length - 64) for (let i = c; i < c + 48 && B[i]; i++) s += String.fromCharCode(B[i]);
      names.set(k, s);
    }
    return names.get(k);
  };
  const text = (p, most = 48) => ok(p) ? String.fromCharCode(...new Uint16Array(buf, p + 12, Math.max(0, Math.min(at(p + 8), most)))) : '';
  const fieldOf = (o, wanted, from, to) => {
    for (let q = from; q < to; q += 4) if (className(at(o + q)) === wanted) return at(o + q);
    return 0;
  };

  const rgb = (c, out, o) => { out[o] = c & 255; out[o + 1] = c >> 8 & 255; out[o + 2] = c >> 16 & 255; };
  // Art and colours are numbered by the headset the first time each is seen, so frames stay small.
  const host = () => window.QuestHost && QuestHost.model ? QuestHost : null;
  const numbers = new Map();
  const numbered = (key, make) => {
    if (!numbers.has(key)) numbers.set(key, make());
    return numbers.get(key);
  };
  let facing = new Map();
  const model = path => host() ? host().model(path) : -1;
  // The animation set only exists once a creature has been on screen. Until then its species' main sheet will do.
  const unitModel = u => {
    const c = at(u + ACTOR.animation);
    if (ok(c)) return numbered('a' + c, () => model(text(at(c + 0xc), 160)));
    const a = at(u + ACTOR.asset), t = ok(a) ? at(a + 0x12c) : 0;
    return ok(t) ? numbered('t' + t, () => model(text(at(t + 0x18), 160))) : -1;
  };
  const buildingModel = (b, a) => {
    const variant = Math.max(0, at(b + 0x98)), ruin = at(b + 0xb8) === 1;
    return numbered('b' + a + (ruin ? 'r' : 'm') + variant, () => {
      const path = text(at(a + 0x4c), 160) || text(at(a + 0x50), 160) + text(at(a + 8), 160);
      const found = ruin ? model(`${path}/ruin_${variant}`) : -1;
      return found >= 0 ? found : model(`${path}/main_${variant}`);
    });
  };
  const kingdomAsset = k => ok(k) ? fieldOf(k, 'ColorAsset', 0x10, 0xc0) : 0;
  const kingdomPalette = c => !ok(c) || !host() ? -1 : numbered('k' + c, () =>
    host().palette([0, 1, 2, 3, 4].map(i => at(c + 0x2c + 4 * i) & 0xffffff).join()));
  const skinPalette = i => !SKINS[i] || !host() ? -1 : numbered('s' + i, () =>
    host().palette([0, 1, 2, 3].map(k => parseInt(SKINS[i].substr(k * 6, 6), 16)).join()));

  const kingdomColor = k => {
    const c = kingdomAsset(k);
    return c ? at(c + ACTOR.colorKey) & 0xffffff : 0;
  };
  // Zones are 8x8 tiles, so each city's colour is looked up once per terrain pass.
  const cityColor = (city, memo) => {
    if (!memo.has(city)) memo.set(city, kingdomColor(fieldOf(city, 'Kingdom', 0x10, 0x100)));
    return memo.get(city);
  };
  const cityOf = t => { const z = at(t + TILE.zone), c = ok(z) ? at(z + 0x38) : 0; return ok(c) ? c : 0; };

  // 0xBBGGRR, like the game's own colours.
  const tone = id => /lava|fire|napalm|explo|bomb|nuke|meteor/.test(id) ? 0x2a7cff : /acid|poison|plague/.test(id) ? 0x3ce65a :
    /rain|water|tsunami/.test(id) ? 0xf0a050 : /snow|ice|cold|freez/.test(id) ? 0xfff0e0 : /lightning|bless|gold|holy/.test(id) ? 0x9ef4ff :
    /blood|rage|madness/.test(id) ? 0x3030d0 : 0xd8d8d8;

  window.QuestWorld = {
    ready,
    size: () => ready() ? size() : null,

    /** n*n cells from (x0,y0), step tiles each: height, r, g, b, flags (1 liquid, 2 off the map, 4 burning). */
    terrain(x0, y0, step, n) {
      const out = new Uint8Array(n * n * 5), [w, h] = size(), items = tileList() + ARRAY.items, memo = new Map();
      const f64 = new Float64Array(buf);
      for (let j = 0, o = 0; j < n; j++) for (let i = 0; i < n; i++, o += 5) {
        const x = x0 + i * step, y = y0 + j * step;
        if (x < 0 || y < 0 || x >= w || y >= h) { out[o + 4] = 2; continue; }
        const t = at(items + 4 * (y * w + x)), ty = at(t + TILE.type), d = at(t + TILE.data);
        if (!ok(ty) || !ok(d)) { out[o + 4] = 2; continue; }
        out[o] = Math.max(0, Math.min(255, at(d + 12)));
        rgb(at(ty + TYPE.color), out, o + 1);
        const burned = at(t + TILE.burned);
        if (burned > 0) for (let c = 1; c < 4; c++) out[o + c] *= 1 - Math.min(burned, 15) / 30;
        if (B[d + 0x20]) for (let c = 1; c < 4; c++) out[o + c] = (out[o + c] + 2 * 235) / 3;
        const city = cityOf(t), tint = city ? cityColor(city, memo) : 0;
        if (tint) {
          const edge = x + step >= w || y + step >= h || x < step || y < step ||
            cityOf(at(items + 4 * (y * w + x + step))) !== city || cityOf(at(items + 4 * (y * w + x - step))) !== city ||
            cityOf(at(items + 4 * ((y + step) * w + x))) !== city || cityOf(at(items + 4 * ((y - step) * w + x))) !== city;
          const m = edge ? 0.75 : 0.18;
          for (let c = 0; c < 3; c++) out[o + 1 + c] = out[o + 1 + c] * (1 - m) + (tint >> 8 * c & 255) * m;
        }
        out[o + 4] = (B[ty + TYPE.liquid] ? 1 : 0) | (f64[(d + 0x18) >> 3] > 0 ? 4 : 0);
      }
      return out;
    },

    /**
     * Buildings and plants in the region, 11 numbers each: x, y, lift, model, facing x, facing y, scale, stance,
     * kingdom palette, skin palette, and the BuildingType used when there is no model.
     */
    buildings(x0, y0, x1, y1, limit) {
      const out = [];
      each('buildings', b => {
        const x = F[(b + SIM.pos) >> 2], y = F[(b + SIM.pos + 4) >> 2], a = at(b + BUILDING.asset);
        if (!(x >= x0 && x < x1 && y >= y0 && y < y1) || !ok(a)) return true;
        const scale = F[(b + SIM.scale + 4) >> 2];
        out.push(x, y, 0, buildingModel(b, a), -1, 0, scale > 0.01 && scale < 5 ? scale : 0.25, 0,
          kingdomPalette(at(b + BUILDING.colorAsset)), -1, at(a + BUILDING.kind));
        return out.length < limit * 11;
      });
      return out;
    },

    /** Creatures in the region, same layout, with kind 100. They face where they walk and keep facing it at rest. */
    units(x0, y0, x1, y1, limit) {
      const out = [], seen = new Map();
      each('units', u => {
        const x = F[(u + SIM.pos) >> 2], y = F[(u + SIM.pos + 4) >> 2];
        if (!(x >= x0 && x < x1 && y >= y0 && y < y1)) return true;
        let face = facing.get(u) || (B[u + ACTOR.flip] ? [1, 0] : [-1, 0]);
        const moving = B[u + ACTOR.moving] === 1, data = at(u + ACTOR.data);
        if (moving) {
          const dx = F[(u + ACTOR.next) >> 2] - x, dy = F[(u + ACTOR.next + 4) >> 2] - y, d = Math.hypot(dx, dy);
          if (d > 0.05 && d < 40) face = [dx / d, dy / d];
        }
        seen.set(u, face);
        const scale = F[(u + SIM.scale + 4) >> 2];
        out.push(x, y, F[(u + SIM.height) >> 2], unitModel(u), face[0], face[1], scale > 0.005 && scale < 5 ? scale : 0.1,
          B[u + ACTOR.wet] ? 2 : moving ? 1 : 0, kingdomPalette(kingdomAsset(at(u + SIM.kingdom))),
          ok(data) ? skinPalette(at(data + 0x14c)) : -1, 100);
        return out.length < limit * 11;
      });
      facing = seen;
      return out;
    },

    /** Falling drops (201), projectiles (202) and one-off effects (203), same layout. */
    effects(x0, y0, x1, y1, limit) {
      const out = [], add = (x, y, lift, kind, size, color) => {
        if (x >= x0 && x < x1 && y >= y0 && y < y1 && out.length < limit * 6) out.push(x, y, lift, kind, size, color);
      };
      const list = l => ok(l) && ok(at(l + 8)) ? [at(l + 8) + ARRAY.items, Math.min(at(l + 12), 5000)] : [0, 0];
      const drops = at(map + MAP.drops);
      if (ok(drops)) {
        const [p, n] = list(at(drops + 8));
        for (let i = 0; i < n; i++) {
          const d = at(p + 4 * i);
          if (!ok(d) || !B[d + 0x30]) continue;
          const asset = at(d + 0x44);
          add(F[(d + 0x20) >> 2], F[(d + 0x24) >> 2], Math.max(0, F[(d + 0x3c) >> 2]), 201, 1, tone(ok(asset) ? text(at(asset + 8)) : ''));
        }
      }
      each('projectiles', o => {
        const q = (o + 0x48) >> 2;
        add(F[q], F[q + 1], Math.max(0, F[q + 2]), 202, 1, 0xffffff);
        return true;
      });
      const stack = at(map + MAP.effects);
      if (ok(stack)) {
        const [p, n] = list(at(stack + 0x30));
        for (let i = 0; i < n; i++) {
          const c = at(p + 4 * i);
          if (!ok(c) || at(c + 0x2c) <= 0) continue;
          const asset = at(c + 0x44), id = ok(asset) ? text(at(asset + 8)) : '';
          const big = /explo|nuke|bomb|boom|napalm|lightning|meteor|fire/.test(id);
          if (!big) continue;
          const [e, m] = list(at(c + 0x30));
          for (let j = 0; j < m; j++) {
            const fx = at(e + 4 * j);
            if (!ok(fx) || !B[fx + 0x2d]) continue;
            const t = at(fx + 0x3c);
            let x = F[(fx + 0x20) >> 2], y = F[(fx + 0x24) >> 2];
            if (!x && !y && ok(t)) { x = at(t + TILE.x); y = at(t + TILE.y); }
            if (x || y) add(x, y, 0, 203, Math.max(0.2, Math.min(4, F[(fx + 0x34) >> 2] || 1)), tone(id));
          }
        }
      }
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
  // Hashes whole words: comparing a frame has to cost less than sending it.
  const hash = b => {
    const n = b.length >> 2, w = b.byteOffset & 3 ? new Int32Array(b.slice(0, n * 4).buffer) : new Int32Array(b.buffer, b.byteOffset, n);
    let h = b.length;
    for (let i = 0; i < n; i++) h = Math.imul(h ^ w[i], 0x5bd1e995) + 1 | 0;
    for (let i = n * 4; i < b.length; i++) h = Math.imul(h ^ b[i], 0x5bd1e995) | 0;
    return h;
  };

  let region = null, version = 0, sent = {}, timer = 0, beat = 0;
  // Frame rate of the game itself. When it struggles, the 3D stream backs off so the simulation gets the time.
  let frames = 0, since = performance.now(), fps = 60, ticks = 0;
  const count = () => { frames++; requestAnimationFrame(count); };
  requestAnimationFrame(count);
  setInterval(() => {
    const now = performance.now();
    fps = frames * 1000 / (now - since);
    frames = 0; since = now;
    if (window.QuestHost && QuestHost.onFps) QuestHost.onFps(Math.round(fps));
  }, 2000);
  // In 3D view the flat screen is only a control panel, so 36 fps there leaves headroom for the headset.
  const limit = n => { try { unityInstance.SendMessage('WebGLInputHelper', 'SetFPSLimit', n); } catch (_) {} };

  const stream = () => {
    if (!region || (fps < 24 && ++ticks % 2) || !ready()) return;
    const W = QuestWorld, { x0, y0, step, n } = region, x1 = x0 + n * step, y1 = y0 + n * step, tag = [version, x0, y0, step, n];
    const push = (name, bytes, always) => {
      const h = hash(bytes) ^ version;
      if (!always && sent[name] === h) return;
      sent[name] = h;
      QuestHost[name](pack(bytes), x0, y0, step, n);
    };
    const floats = a => new Uint8Array(new Float32Array(a).buffer);
    if (beat % (n > 160 ? 5 : 3) === 0) push('onTerrain', W.terrain(x0, y0, step, n));
    if (beat % 8 === 0 || sent.v !== version) push('onBuildings', floats(W.buildings(x0, y0, x1, y1, 12000)));
    push('onUnits', floats(W.units(x0, y0, x1, y1, 5000)));
    push('onEffects', floats(W.effects(x0, y0, x1, y1, 1200)));
    sent.v = version;
    beat++;
  };
  /** Starts sending the region to the headset. Pass n = 0 to stop. */
  QuestWorld.watch = (x0, y0, step, n) => {
    region = n ? { x0, y0, step, n } : null;
    version++;
    beat = 0;
    if (region && !timer) { timer = setInterval(stream, 66); limit(36); }
    if (!region && timer) { clearInterval(timer); timer = 0; limit(72); }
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
      if (aim.down) { q.cancel(); aim.down = false; }
      wait = 1;
      return;
    }
    const [u, v] = QuestWorld.toScreen(aim.x, aim.y);
    if (u > 0.02 && u < 0.98 && v > 0.03 && v < 0.79) {
      tries = 0;
      if (aim.pick) { q.pick(u, v, aim.pick); aim = null; return; }
      if (aim.press) { q.down(u, v); aim.down = true; } else q.move(u, v);
      if (aim.lift) { q.up(); aim = null; return; }
      if (aim.press && aim.release) { aim.lift = true; wait = 3; return; }
      if (!aim.press) aim = null;
      else wait = 1;
      return;
    }
    if (++tries > 16) { q.cancel(); aim = null; tries = 0; return; }
    q.cancel();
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
  QuestWorld.pick = (x, y, mode) => target({ x, y, pick: mode });
  // PowerButtonSelector.selectedButton: whether a power is in hand.
  QuestWorld.holding = () => { const b = ready() ? at(map + 0x30) : 0; return ok(b) && ok(at(b + 0x74)); };
  QuestWorld.busy = () => !!aim;
  QuestWorld.release = () => { if (aim && aim.press) aim.release = true; else QuestBridge.up(); };
})();
