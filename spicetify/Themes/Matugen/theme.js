// Matugen — Material You тема для Spotify.
// 1. Цвета системы: matugen пишет matugen-colors.json рядом с xpui, тема перечитывает его
//    при возврате в окно и раз в несколько секунд — обои сменились, Spotify перекрасился без перезапуска.
// 2. Сатурн в правом нижнем углу главной панели — тот же, что в настройках glass:
//    планета с полосами, наклонное кольцо, бегущие частицы и луна. Рисуется в OffscreenCanvas
//    внутри воркера, 30 кадров в секунду: главный поток Spotify не тратит на него ничего.
// 3. Класс matugen-playing на <html> — кнопка play меняет форму (квадрат ↔ круг).
(function matugen() {
    if (!window.Spicetify?.Player?.addEventListener || !document.body) {
        setTimeout(matugen, 200);
        return;
    }

    let port = null; // воркер Сатурна (или заглушка без воркера)
    let canvas = null;
    let resizeObs = null;

    // ───────── цвета ─────────
    const style = document.createElement("style");
    style.id = "matugen-live-colors";
    // Spotify injects colors.css as a <link> in <body>, after <head>. Appending
    // the live palette at the end of <body> (and giving it a stronger selector)
    // ensures it overrides the baked fallback colors.
    document.body.appendChild(style);

    let lastColors = "";
    let palette = null;
    const rgb = (hex) => {
        const n = parseInt(hex.slice(1), 16);
        return `${(n >> 16) & 255},${(n >> 8) & 255},${n & 255}`;
    };

    async function loadColors() {
        let text;
        try {
            const r = await fetch(`matugen-colors.json?t=${Date.now()}`, { cache: "no-store" });
            if (!r.ok) return;
            text = await r.text();
        } catch {
            return;
        }
        if (text === lastColors) return;
        let c;
        try {
            c = JSON.parse(text);
        } catch {
            return;
        }
        lastColors = text;
        palette = c;
        let css = ":root:root{";
        for (const [k, v] of Object.entries(c)) {
            if (!/^#[0-9a-f]{6}$/i.test(v)) continue;
            css += `--spice-${k}:${v};--spice-rgb-${k}:${rgb(v)};`;
        }
        style.textContent = `${css}}`;
        sendMatugenColors();
    }

    loadColors();
    setInterval(() => document.visibilityState === "visible" && loadColors(), 4000);
    window.addEventListener("focus", loadColors);

    // ───────── play / pause ─────────
    const root = document.documentElement;
    const syncPlaying = () => {
        let on = false;
        try {
            on = !!Spicetify.Player.isPlaying();
        } catch {} // плеер ещё не готов
        root.classList.toggle("matugen-playing", on);
    };
    Spicetify.Player.addEventListener("onplaypause", syncPlaying);
    Spicetify.Player.addEventListener("songchange", syncPlaying);
    syncPlaying();

    // ───────── Сатурн ─────────
    // Код рисования — одна функция: в воркере ей отдают self, без воркера — объект-заглушку.
    function matugenRuntime(scope) {
        const TAU = Math.PI * 2;
        let ctx = null;
        let canvas = null;
        let dpr = 1;
        let K = 1.6;
        let W = 0;
        let H = 0;
        let colors = { planet: "#ffb4a9", band: "#f9ba80", ring: "#f9dcd8" };
        let running = false;
        let still = false;
        let t0 = 0;
        let tPaused = 0;
        let last = 0;
        let timer = 0;
        const raf = scope.requestAnimationFrame ? scope.requestAnimationFrame.bind(scope) : (f) => setTimeout(() => f(performance.now()), 16);
        const caf = scope.cancelAnimationFrame ? scope.cancelAnimationFrame.bind(scope) : clearTimeout;

        function shade(hex, f) {
            const n = parseInt(hex.slice(1), 16);
            let r = (n >> 16) & 255;
            let g = (n >> 8) & 255;
            let b = n & 255;
            if (f >= 1) {
                r = Math.min(255, r * f);
                g = Math.min(255, g * f);
                b = Math.min(255, b * f);
            } else {
                r *= f;
                g *= f;
                b *= f;
            }
            return `rgb(${r | 0},${g | 0},${b | 0})`;
        }

        function draw(t) {
            if (!ctx) return;
            ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
            ctx.clearRect(0, 0, W, H);
            const k = K;
            const cx = W / 2;
            const cy = H / 2 + 4 * k * Math.sin(t * TAU * 4);
            const r = 44 * k;
            const flat = 0.25;
            ctx.translate(cx, cy);
            ctx.rotate(((-18 + 1.5 * Math.sin(t * TAU * 2)) * Math.PI) / 180);

            const ring = (rx, w, alpha, front) => {
                ctx.globalAlpha = alpha;
                ctx.lineWidth = w;
                ctx.beginPath();
                ctx.ellipse(0, 0, rx, rx * flat, 0, front ? 0 : Math.PI, front ? Math.PI : TAU);
                ctx.stroke();
            };
            const rings = (front) => {
                ctx.strokeStyle = colors.ring;
                ring(66 * k, 1.5 * k, 0.55, front);
                ring(82 * k, 12 * k, 0.5, front);
                ring(102 * k, 3 * k, 0.8, front);
                ctx.globalAlpha = 1;
            };
            const grains = (front) => {
                ctx.fillStyle = colors.ring;
                for (let i = 0; i < 14; i++) {
                    const seed = (i * 0.6180339) % 1;
                    const a = (i / 14) * TAU + t * TAU * (3 - 1.6 * seed);
                    if (Math.sin(a) > 0 !== front) continue;
                    const rx = (70 + 34 * seed) * k;
                    const s = ((2 + 2.5 * ((i * 0.37) % 1)) * k) / 2;
                    ctx.beginPath();
                    ctx.arc(rx * Math.cos(a), rx * flat * Math.sin(a), s, 0, TAU);
                    ctx.fill();
                }
            };
            const moonA = t * TAU * 2 + 1;
            const moonFront = Math.sin(moonA);
            const moon = () => {
                const s = ((9 + 2 * moonFront) * k) / 2;
                ctx.fillStyle = colors.band;
                ctx.beginPath();
                ctx.arc(116 * k * Math.cos(moonA), k * (116 * 0.42 * Math.sin(moonA) - 22 * Math.cos(moonA)), s, 0, TAU);
                ctx.fill();
            };

            rings(false);
            grains(false);
            if (moonFront <= 0) moon();

            // планета: светлая сторона сверху-слева
            const g = ctx.createLinearGradient(-r * 0.6, -r * 0.9, r * 0.6, r * 0.9);
            g.addColorStop(0, shade(colors.planet, 1.15));
            g.addColorStop(1, shade(colors.planet, 1 / 1.9));
            ctx.fillStyle = g;
            ctx.beginPath();
            ctx.arc(0, 0, r, 0, TAU);
            ctx.fill();

            // полосы — между широтами, обрезаны кругом планеты
            ctx.save();
            ctx.clip();
            ctx.globalAlpha = 0.55;
            ctx.fillStyle = colors.band;
            for (const [a, b] of [
                [-0.62, -0.48],
                [-0.18, 0.02],
                [0.3, 0.4],
            ]) {
                ctx.fillRect(-r, a * r, 2 * r, (b - a) * r);
            }
            ctx.restore();
            ctx.globalAlpha = 1;

            rings(true);
            grains(true);
            if (moonFront > 0) moon();
        }

        // 30 кадров в секунду: движение медленное (круг за минуту), больше не нужно
        function frame(now) {
            timer = 0;
            if (!running) return;
            if (now - last >= 33) {
                last = now;
                draw(((now - t0) / 60000) % 1);
            }
            timer = raf(frame);
        }
        function start() {
            if (running || still || !ctx) return;
            running = true;
            t0 = performance.now() - tPaused * 60000;
            timer = raf(frame);
        }
        function stop() {
            if (!running) return;
            running = false;
            tPaused = ((performance.now() - t0) / 60000) % 1;
            if (timer) caf(timer);
            timer = 0;
        }

        scope.onmessage = (e) => {
            const m = e.data;
            if (m.canvas) {
                canvas = m.canvas;
                ctx = canvas.getContext("2d");
            }
            if (m.size) {
                [W, H, dpr, K] = m.size;
                if (canvas) {
                    canvas.width = Math.round(W * dpr);
                    canvas.height = Math.round(H * dpr);
                }
            }
            if (m.colors) colors = m.colors;
            if ("still" in m) still = m.still;
            if (still) stop();
            if ("run" in m) m.run ? start() : stop();
            if (!running) draw(tPaused);
        };
    }

    function sendMatugenColors() {
        if (!port || !palette) return;
        port.postMessage({
            colors: {
                planet: palette["button"] || "#ffb4a9",
                band: palette["tertiary"] || palette["button"] || "#f9ba80",
                ring: palette["text"] || "#f9dcd8",
            },
        });
    }

    const reduce = matchMedia("(prefers-reduced-motion: reduce)");
    const shouldRun = () => document.visibilityState === "visible";

    function mount(host) {
        if (port) port.terminate?.();
        canvas = document.createElement("canvas");
        canvas.id = "matugen-planet";
        canvas.setAttribute("aria-hidden", "true");
        host.prepend(canvas);

        try {
            if (!canvas.transferControlToOffscreen) throw 0;
            const src = `(${matugenRuntime})(self)`;
            const worker = new Worker(URL.createObjectURL(new Blob([src], { type: "text/javascript" })));
            const off = canvas.transferControlToOffscreen();
            worker.postMessage({ canvas: off }, [off]);
            port = worker;
        } catch {
            // без воркера — тот же код в главном потоке
            const scope = { requestAnimationFrame: window.requestAnimationFrame.bind(window), cancelAnimationFrame: window.cancelAnimationFrame.bind(window) };
            matugenRuntime(scope);
            const c = canvas;
            port = { postMessage: (data) => scope.onmessage({ data }), terminate() {} };
            port.postMessage({ canvas: c });
        }

        const size = () => {
            // масштаб: по ширине панели, от 1 до 1.6 (как в настройках glass)
            const w = host.clientWidth;
            const k = Math.max(0.9, Math.min(1.6, w / 700));
            const W = Math.round(260 * k);
            const H = Math.round(218 * k);
            canvas.style.width = `${W}px`;
            canvas.style.height = `${H}px`;
            port.postMessage({ size: [W, H, window.devicePixelRatio || 1, k] });
        };
        resizeObs?.disconnect();
        resizeObs = new ResizeObserver(size);
        resizeObs.observe(host);
        size();
        sendMatugenColors();
        port.postMessage({ still: reduce.matches, run: shouldRun() });
    }

    // Planète décorative retirée : le thème ne dessine plus de planète.
    document.getElementById("matugen-planet")?.remove();
})();
