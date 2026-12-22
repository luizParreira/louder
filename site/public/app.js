(() => {
  "use strict";

  setupCopyButtons();
  startClock();

  const canvas = document.querySelector("[data-scope]");
  if (canvas) startDemo(canvas);

  function setupCopyButtons() {
    for (const button of document.querySelectorAll("[data-copy]")) {
      const code = button.closest(".cmd").querySelector("[data-copy-text]");
      const label = button.getAttribute("aria-label");
      let timer;
      button.addEventListener("click", async () => {
        try {
          await navigator.clipboard.writeText(code.textContent.trim());
          button.classList.add("done");
          button.setAttribute("aria-label", "Copied");
        } catch {
          const range = document.createRange();
          range.selectNodeContents(code);
          const selection = getSelection();
          selection.removeAllRanges();
          selection.addRange(range);
        }
        clearTimeout(timer);
        timer = setTimeout(() => {
          button.classList.remove("done");
          button.setAttribute("aria-label", label);
        }, 1600);
      });
    }
  }

  function startClock() {
    const clock = document.querySelector("[data-clock]");
    if (!clock) return;
    const format = new Intl.DateTimeFormat(undefined, { weekday: "short", hour: "numeric", minute: "2-digit" });
    const tick = () => (clock.textContent = format.format(new Date()));
    tick();
    setInterval(tick, 15000);
  }

  function startDemo(canvas) {
    const CEILING_DB = -1;
    const RAMP_DB_PER_S = 3;
    const BARS_PER_S = 20;
    const STEP = 1 / BARS_PER_S;
    const LOOP_S = 21;
    const TOP_DB = 4;
    const PROFILES = {
      headphones: { cap: 6, guard: -14, name: "AirPods", badge: "Headphones" },
      speakers: { cap: 12, guard: -10, name: "MacBook Pro Speakers", badge: "Speakers" },
    };
    const SCENES = [
      { until: 7, label: "a podcast recorded too quietly" },
      { until: 13, label: "a song that's already loud" },
      { until: 20, label: "a film with whispered dialogue (and one door slam)" },
      { until: LOOP_S, label: "nothing" },
    ];
    const ICONS = {
      speaker: '<path d="M2 6h3l4-3v10L5 10H2z"/><path d="M11.5 5.5a3.5 3.5 0 0 1 0 5" fill="none"/>',
      wave: '<path d="M2 6h3l4-3v10L5 10H2z"/><path d="M11 5.5a3.5 3.5 0 0 1 0 5M13 3.5a6.5 6.5 0 0 1 0 9" fill="none"/>',
      up: '<path d="M4 12 12 4M6 4h6v6" fill="none"/>',
      wait: '<circle cx="3.5" cy="8" r="1"/><circle cx="8" cy="8" r="1"/><circle cx="12.5" cy="8" r="1"/>',
      hold: '<path d="M3 6h10M3 10h10" fill="none"/>',
      shield: '<path d="M8 2 3 4v4c0 3 2.2 5 5 6 2.8-1 5-3 5-6V4z" fill="none"/>',
      shieldOn: '<path d="M8 2 3 4v4c0 3 2.2 5 5 6 2.8-1 5-3 5-6V4z"/>',
    };
    const GLYPHS = {
      headphones: '<path d="M3 12V10a7 7 0 0 1 14 0v2" fill="none" stroke="currentColor" stroke-width="1.6"/><rect x="2.5" y="11" width="4" height="6" rx="1.5" fill="currentColor"/><rect x="13.5" y="11" width="4" height="6" rx="1.5" fill="currentColor"/>',
      speakers: '<rect x="5" y="2" width="10" height="16" rx="2.5" fill="none" stroke="currentColor" stroke-width="1.6"/><circle cx="10" cy="12.5" r="2.6" fill="currentColor"/><circle cx="10" cy="6" r="1.2" fill="currentColor"/>',
    };

    const ui = {
      stage: document.querySelector("[data-stage]"),
      scene: document.querySelector("[data-scene]"),
      sceneRow: document.querySelector(".scene"),
      panel: document.querySelector("[data-panel]"),
      panelToggle: document.querySelector("[data-panel-toggle]"),
      power: document.querySelector("[data-power]"),
      summary: document.querySelector("[data-summary]"),
      boost: document.querySelector("[data-boost]"),
      boostOut: document.querySelector("[data-boost-out]"),
      output: document.querySelector("[data-output]"),
      deviceName: document.querySelector("[data-device-name]"),
      badge: document.querySelector("[data-badge]"),
      glyph: document.querySelector("[data-glyph]"),
      activity: document.querySelector("[data-activity]"),
      limiter: document.querySelector("[data-limiter]"),
    };

    const RIBBONS = [
      { src: "out", lane: -0.62, wave: 0.3, cycles: 1.7, phase: 1.1, drift: 0.3, thick: 0.34, base: 4, fill: "rgba(255,154,136,0.34)" },
      { src: "in", lane: -0.3, wave: 0.34, cycles: 2.2, phase: 0.2, drift: 0.42, thick: 0.4, base: 5, fill: "rgba(147,198,237,0.3)" },
      { src: "in", lane: 0.32, wave: 0.3, cycles: 1.5, phase: 2.3, drift: -0.34, thick: 0.44, base: 5, fill: "rgba(147,198,237,0.4)" },
      { src: "in", lane: 0, wave: 0.42, cycles: 1.3, phase: 4.1, drift: 0.26, thick: 0.5, base: 6, fill: "rgba(147,198,237,0.55)" },
      { src: "out", lane: 0.6, wave: 0.32, cycles: 1.4, phase: 3.2, drift: -0.28, thick: 0.42, base: 5, fill: "rgba(255,154,136,0.88)", glint: true },
    ];
    const SWAY = { amount: 0.5, cycles: 1.05, drift: 0.22 };
    const FLOOR = 0.05;
    const SCALE = 1.5;
    const kernel = (sigma) => {
      const r = Math.ceil(sigma * 2);
      const weights = Array.from({ length: r * 2 + 1 }, (_, k) => Math.exp(-((k - r) ** 2) / (2 * sigma ** 2)));
      const total = weights.reduce((a, b) => a + b, 0);
      return weights.map((weight) => weight / total);
    };
    const FLOW = kernel(4);
    const SHARP = kernel(1.5);

    const settings = { on: true, boost: 6, device: "headphones" };
    const sim = { t: 0, count: 0, applied: 0, loudPow: 1e-9, silentFor: 0, lastCatch: -10, target: 0 };
    const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
    let bars = [];
    let capacity = 210;
    let carry = 0;
    let last = 0;
    let running = false;
    let visible = 0;
    let onScreen = true;
    let lastStatus = 0;
    let sceneIndex = -1;

    const ctx = canvas.getContext("2d");
    const dpr = () => Math.min(window.devicePixelRatio || 1, 2);

    function hash(i) {
      let x = Math.imul(i ^ 0x9e3779b9, 0x85ebca6b);
      x ^= x >>> 13;
      x = Math.imul(x, 0xc2b2ae35);
      x ^= x >>> 16;
      return (x >>> 0) / 4294967296;
    }

    function noise(t) {
      const i = Math.floor(t);
      const f = t - i;
      const u = f * f * (3 - 2 * f);
      return hash(i) * (1 - u) + hash(i + 1) * u;
    }

    function signal(time) {
      const t = ((time % LOOP_S) + LOOP_S) % LOOP_S;
      if (t < 7) {
        if (t > 5.1 && t < 5.5) return { peak: -4 + 2 * noise(t * 20), crest: 7 };
        if (noise(t * 1.6 + 50) < 0.32) return { peak: -90, crest: 10 };
        const syllable = Math.pow(noise(t * 6.5), 1.4);
        return { peak: -44 + 22 * syllable + 4 * noise(t * 19 + 9), crest: 10 };
      }
      if (t < 13) {
        const kick = Math.exp(-((t * 2) % 1) * 6);
        return { peak: -10 + 6 * kick + 2 * noise(t * 17), crest: 7 };
      }
      if (t < 20) {
        const slam = t - 17.2;
        if (slam >= 0 && slam < 0.5) return { peak: Math.max(-36, -1.5 - 30 * slam), crest: 5 };
        if (noise(t * 0.9 + 20) < 0.35) return { peak: -90, crest: 11 };
        return { peak: -38 + 7 * noise(t * 6 + 3) + 3 * noise(t * 21), crest: 11 };
      }
      return { peak: -90, crest: 10 };
    }

    function profile() {
      return PROFILES[settings.device];
    }

    function effectiveBoost() {
      return Math.min(settings.boost, profile().cap);
    }

    function step(steady) {
      const { peak, crest } = signal(sim.t);
      const input = Math.min(peak, -1.5);
      const power = Math.pow(10, (input - crest) / 10);
      sim.loudPow += (power - sim.loudPow) * (1 - Math.exp(-STEP / 0.4));
      const loudness = 10 * Math.log10(sim.loudPow + 1e-12);
      const silent = input < -70;
      sim.silentFor = silent ? sim.silentFor + STEP : 0;

      const boost = settings.on ? effectiveBoost() : 0;
      const target = Math.max(0, Math.min(boost, profile().guard - loudness));
      if (steady || target < sim.applied) sim.applied = target;
      else if (!silent) sim.applied = Math.min(target, sim.applied + RAMP_DB_PER_S * STEP);
      sim.target = target;

      const out = input + sim.applied;
      const caught = Math.max(0, out - CEILING_DB);
      if (caught > 0.5) sim.lastCatch = sim.t;
      bars.push({ input, out, silent });
      if (bars.length > capacity) bars.splice(0, bars.length - capacity);
      sim.t += STEP;
      sim.count += 1;
    }

    function height(db) {
      const top = Math.pow(10, TOP_DB / 20);
      return Math.min(1, Math.sqrt(Math.pow(10, db / 20) / top));
    }

    function visibleWidth() {
      const box = canvas.getBoundingClientRect();
      if (ui.panel.classList.contains("closed")) return box.width;
      const panel = ui.panel.getBoundingClientRect();
      const overlaps =
        panel.left < box.right && panel.right > box.left && panel.top < box.bottom && panel.bottom > box.top;
      if (!overlaps) return box.width;
      return Math.max(box.width * 0.4, panel.left - box.left - 40);
    }

    function resize() {
      const ratio = dpr();
      const width = Math.round(canvas.clientWidth * ratio);
      const heightPx = Math.round(canvas.clientHeight * ratio);
      if (canvas.width !== width || canvas.height !== heightPx) {
        canvas.width = width;
        canvas.height = heightPx;
      }
      visible = visibleWidth();
      const seconds = Math.max(3, Math.min(10, visible / 140));
      capacity = Math.round(seconds * BARS_PER_S) + 2;
      if (bars.length > capacity) bars.splice(0, bars.length - capacity);
    }

    function smoothed(values, weights = FLOW) {
      const n = values.length;
      const out = new Float32Array(n);
      const r = (weights.length - 1) / 2;
      for (let i = 0; i < n; i++) {
        let sum = 0;
        for (let k = 0; k < weights.length; k++) {
          const j = Math.min(n - 1, Math.max(0, i + k - r));
          sum += values[j] * weights[k];
        }
        out[i] = sum;
      }
      return out;
    }

    function draw() {
      const ratio = dpr();
      const w = canvas.width;
      const h = canvas.height;
      const end = Math.min(w, Math.round(visible * ratio));
      const mid = h / 2;
      const half = mid - 6 * ratio;
      const pitch = end / (capacity - 2);
      const offset = carry * pitch;
      const edge = Math.min(160 * ratio, end * 0.18);

      ctx.clearRect(0, 0, w, h);

      const n = bars.length;
      if (n < 2) return;
      const x0 = end - (n - 1) * pitch - offset - pitch / 2;
      const first = sim.count - n;
      const series = {
        in: smoothed(bars.map((bar) => (bar.silent ? 0 : height(bar.input)))),
        out: smoothed(bars.map((bar) => (bar.silent ? 0 : height(Math.min(bar.out, CEILING_DB))))),
        caught: smoothed(
          bars.map((bar) => (bar.silent ? 0 : Math.min(1, Math.max(0, bar.out - CEILING_DB - 0.5) / 3))),
          SHARP
        ),
      };
      const at = (values, u) => {
        const i = Math.floor(u);
        const f = u - i;
        return values[i] * (1 - f) + values[Math.min(n - 1, i + 1)] * f;
      };
      const dx = 3 * ratio;
      const start = Math.max(0, x0);
      const swayLength = Math.max(24, capacity / SWAY.cycles);

      for (const ribbon of RIBBONS) {
        const amp = series[ribbon.src];
        const length = Math.max(24, capacity / ribbon.cycles);
        const reach = SWAY.amount + Math.abs(ribbon.lane) + ribbon.wave;
        const top = [];
        const bottom = [];
        const glints = [];
        for (let x = start; x <= end + dx; x += dx) {
          const u = Math.min(n - 1, Math.max(0, (x - x0) / pitch));
          const span = Math.min(half, Math.max(FLOOR, at(amp, u)) * half * SCALE);
          const thickness = ribbon.base * ratio + span * ribbon.thick;
          const angle = ((first + u) / length) * Math.PI * 2 + ribbon.phase + ribbon.drift * sim.t;
          const sway = ((first + u) / swayLength) * Math.PI * 2 + SWAY.drift * sim.t;
          const position = (SWAY.amount * Math.sin(sway) + ribbon.lane + ribbon.wave * Math.sin(angle)) / reach;
          const center = mid - position * Math.max(0, span - thickness / 2);
          top.push(x, center - thickness / 2);
          bottom.push(x, center + thickness / 2);
          if (ribbon.glint) glints.push(at(series.caught, u), position >= 0 ? center - thickness / 2 : center + thickness / 2);
        }
        ctx.beginPath();
        ctx.moveTo(top[0], top[1]);
        for (let k = 2; k < top.length; k += 2) ctx.lineTo(top[k], top[k + 1]);
        for (let k = bottom.length - 2; k >= 0; k -= 2) ctx.lineTo(bottom[k], bottom[k + 1]);
        ctx.closePath();
        ctx.fillStyle = ribbon.fill;
        ctx.fill();

        if (glints.length) {
          ctx.save();
          ctx.lineCap = "round";
          ctx.lineWidth = 3 * ratio;
          ctx.shadowColor = "rgba(255,255,255,0.95)";
          ctx.shadowBlur = 14 * ratio;
          for (let k = 2; k < glints.length; k += 2) {
            const strength = glints[k];
            if (strength < 0.04) continue;
            ctx.strokeStyle = `rgba(255,255,255,${Math.min(1, strength * 2.4)})`;
            ctx.beginPath();
            ctx.moveTo(top[k - 2], glints[k - 1]);
            ctx.lineTo(top[k], glints[k + 1]);
            ctx.stroke();
          }
          ctx.restore();
        }
      }

      ctx.save();
      ctx.globalCompositeOperation = "destination-out";
      const fadeIn = ctx.createLinearGradient(0, 0, edge, 0);
      fadeIn.addColorStop(0, "rgba(0,0,0,1)");
      fadeIn.addColorStop(1, "rgba(0,0,0,0)");
      ctx.fillStyle = fadeIn;
      ctx.fillRect(0, 0, edge, h);
      if (end < w) {
        const tail = Math.min(56 * ratio, end * 0.12);
        const fadeOut = ctx.createLinearGradient(end - tail, 0, end, 0);
        fadeOut.addColorStop(0, "rgba(0,0,0,0)");
        fadeOut.addColorStop(1, "rgba(0,0,0,1)");
        ctx.fillStyle = fadeOut;
        ctx.fillRect(end - tail, 0, tail, h);
        ctx.fillStyle = "#000";
        ctx.fillRect(end, 0, w - end, h);
      }
      ctx.restore();
    }

    function setStatus(node, icon, text, catching) {
      const html = `<svg class="st-icon" viewBox="0 0 16 16" width="14" height="14" aria-hidden="true" fill="currentColor" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">${ICONS[icon]}</svg><span>${text}</span>`;
      if (node.dataset.html !== html) {
        node.innerHTML = html;
        node.dataset.html = html;
      }
      node.classList.toggle("catching", Boolean(catching));
    }

    function updateStatus() {
      const applied = `+${Math.max(0, sim.applied).toFixed(1)} dB`;
      const boost = effectiveBoost();
      if (!settings.on) {
        setStatus(ui.activity, "speaker", "Your Mac plays at its normal volume");
      } else if (boost === 0) {
        setStatus(ui.activity, "speaker", "Boost is at 0 dB, so nothing changes");
      } else if (sim.silentFor > 1) {
        setStatus(ui.activity, "wait", "Ready. Waiting for something to play");
      } else if (sim.target < boost - 0.5) {
        setStatus(ui.activity, "hold", "Holding back — this audio is already loud");
      } else if (sim.applied < sim.target - 0.3) {
        setStatus(ui.activity, "up", `Easing in, ${applied}`);
      } else {
        setStatus(ui.activity, "wave", `Boosting ${applied}`);
      }

      ui.limiter.hidden = !settings.on;
      const catching = settings.on && sim.t - sim.lastCatch < 0.6;
      setStatus(
        ui.limiter,
        catching ? "shieldOn" : "shield",
        catching ? "Limiter is catching peaks" : "Limiter is standing by",
        catching
      );

      const index = SCENES.findIndex((scene) => ((sim.t % LOOP_S) + LOOP_S) % LOOP_S < scene.until);
      if (index !== sceneIndex) {
        sceneIndex = index;
        const label = `Now playing: ${SCENES[index].label}`;
        if (reducedMotion.matches || !ui.scene.textContent) {
          ui.scene.textContent = label;
        } else {
          ui.sceneRow.classList.add("swap");
          setTimeout(() => {
            ui.scene.textContent = label;
            ui.sceneRow.classList.remove("swap");
          }, 380);
        }
      }
    }

    function syncControls() {
      const p = profile();
      ui.boost.max = String(p.cap);
      ui.boost.value = String(effectiveBoost());
      ui.boost.disabled = !settings.on;
      ui.boost.style.setProperty("--fill", `${(effectiveBoost() / p.cap) * 100}%`);
      ui.boost.setAttribute("aria-valuetext", `+${effectiveBoost()} dB`);
      ui.boostOut.textContent = `+${effectiveBoost()} dB`;
      ui.power.setAttribute("aria-checked", String(settings.on));
      ui.summary.textContent = settings.on ? "On" : "Off";
      ui.deviceName.textContent = p.name;
      ui.badge.textContent = p.badge;
      ui.glyph.innerHTML = GLYPHS[settings.device];
      ui.output.value = settings.device;
    }

    function prefill() {
      bars = [];
      const start = 7.4 - capacity * STEP;
      Object.assign(sim, { t: start, count: 0, loudPow: 1e-9, lastCatch: start - 10, silentFor: 0 });
      for (let i = 0; i < capacity; i++) step(true);
    }

    function frame(now) {
      if (!running) return;
      const dt = Math.min(0.1, (now - last) / 1000);
      last = now;
      carry += dt * BARS_PER_S;
      while (carry >= 1) {
        step(false);
        carry -= 1;
      }
      draw();
      if (now - lastStatus > 120) {
        updateStatus();
        lastStatus = now;
      }
      requestAnimationFrame(frame);
    }

    function play() {
      if (running || reducedMotion.matches || !onScreen || document.hidden) return;
      running = true;
      last = performance.now();
      requestAnimationFrame(frame);
    }

    function pause() {
      running = false;
    }

    function renderStill() {
      carry = 0;
      prefill();
      draw();
      updateStatus();
    }

    function changed() {
      syncControls();
      if (reducedMotion.matches) renderStill();
      else updateStatus();
    }

    ui.boost.addEventListener("input", () => {
      settings.boost = Number(ui.boost.value);
      changed();
    });
    ui.power.addEventListener("click", () => {
      settings.on = !settings.on;
      changed();
    });
    ui.panelToggle.addEventListener("click", () => {
      const open = ui.panel.classList.toggle("closed") === false;
      ui.panelToggle.setAttribute("aria-expanded", String(open));
      resize();
      if (!running) draw();
    });
    ui.output.addEventListener("change", () => {
      settings.device = ui.output.value === "speakers" ? "speakers" : "headphones";
      changed();
    });

    new ResizeObserver(() => {
      resize();
      if (!running) draw();
    }).observe(canvas);

    new IntersectionObserver(([entry]) => {
      onScreen = entry.isIntersecting;
      onScreen ? play() : pause();
    }).observe(ui.stage);

    document.addEventListener("visibilitychange", () => (document.hidden ? pause() : play()));
    reducedMotion.addEventListener("change", () => {
      if (reducedMotion.matches) {
        pause();
        renderStill();
      } else {
        play();
      }
    });

    resize();
    syncControls();
    renderStill();
    play();
  }
})();
