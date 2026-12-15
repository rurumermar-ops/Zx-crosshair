window.__zxT0 = Date.now();
/* Zx_Crosshair 💎 · web */
(() => {
  "use strict";
  const C = window.ZX_CONFIG || {};
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const fine = matchMedia("(pointer: fine)").matches;
  const visible = el => { const r = el.getBoundingClientRect(); return r.bottom > 0 && r.top < innerHeight; };

  /* ---------- aviso flotante ---------- */
  let toastT;
  function toast(msg) {
    const t = $("#toast");
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(toastT);
    toastT = setTimeout(() => t.classList.remove("show"), 3400);
  }

  /* ---------- título letra a letra ---------- */
  $$(".split").forEach(el => {
    el.innerHTML = [...el.textContent].map((c, i) => `<span class="ch" style="--i:${i}">${c}</span>`).join("");
  });

  /* ---------- estrellas ---------- */
  (function stars() {
    const cv = $("#stars"), ctx = cv.getContext("2d");
    let W, H, pts = [], dpr = Math.min(2, devicePixelRatio || 1), mx = 0, my = 0, smx = 0, smy = 0;
    function size() {
      W = cv.width = innerWidth * dpr; H = cv.height = innerHeight * dpr;
      const n = Math.round(innerWidth * innerHeight / 8000);
      pts = Array.from({ length: n }, () => ({ x: Math.random() * W, y: Math.random() * H, z: Math.random() * .8 + .2,
        r: Math.random() * 1.3 + .3, t: Math.random() * 6.28, s: Math.random() * .03 + .01 }));
    }
    size(); addEventListener("resize", size);
    addEventListener("mousemove", e => { mx = e.clientX / innerWidth - .5; my = e.clientY / innerHeight - .5; }, { passive: true });
    let last = 0;
    function frame(ts) {
      requestAnimationFrame(frame);
      if (document.hidden || ts - last < 33) return; last = ts;
      smx += (mx - smx) * .06; smy += (my - smy) * .06;
      ctx.clearRect(0, 0, W, H);
      const sy = scrollY * dpr * .12;
      for (const p of pts) {
        p.t += p.s * 3;
        const a = (.3 + .4 * Math.sin(p.t)) * p.z;
        const x = ((p.x - smx * 40 * p.z * dpr) % W + W) % W, y = ((p.y - sy * p.z - smy * 40 * p.z * dpr) % H + H) % H;
        ctx.fillStyle = `rgba(230,220,255,${a})`;
        ctx.beginPath(); ctx.arc(x, y, p.r * dpr * p.z, 0, 6.28); ctx.fill();
      }
    }
    if (!reduce) requestAnimationFrame(frame);
  })();

  /* ---------- brillo que sigue al ratón ---------- */
  const glow = $(".cursor-glow");
  if (fine && !reduce) {
    let gx = innerWidth / 2, gy = innerHeight / 2, tx = gx, ty = gy;
    addEventListener("mousemove", e => { tx = e.clientX; ty = e.clientY; }, { passive: true });
    (function loop() { gx += (tx - gx) * .1; gy += (ty - gy) * .1; glow.style.transform = `translate(${gx - 300}px, ${gy - 300}px)`; requestAnimationFrame(loop); })();
  } else glow.style.display = "none";

  /* ---------- barra superior y progreso ---------- */
  const nav = $("#nav"), prog = $(".progress-top");
  const navLinks = $$(".links a");
  function onScroll() {
    nav.classList.toggle("scrolled", scrollY > 30);
    const h = document.documentElement.scrollHeight - innerHeight;
    prog.style.transform = `scaleX(${h > 0 ? scrollY / h : 0})`;
  }
  addEventListener("scroll", onScroll, { passive: true }); onScroll();
  const secObs = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) navLinks.forEach(a => a.classList.toggle("on", a.getAttribute("href") === "#" + e.target.id));
  }), { rootMargin: "-45% 0px -50% 0px" });
  $$("section[id]").forEach(s => secObs.observe(s));

  /* ---------- aparición al hacer scroll ---------- */
  $$(".bento .reveal").forEach((el, i) => el.style.setProperty("--d", (i % 4) * .08 + "s"));
  $$(".chapters.reveal, .tabs").forEach(el => el.style.setProperty("--d", ".1s"));
  const obs = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) { e.target.classList.add("in"); obs.unobserve(e.target); }
  }), { threshold: .12 });
  $$(".reveal").forEach(el => obs.observe(el));

  /* ---------- foco de luz en las tarjetas ---------- */
  $$("[data-spot]").forEach(c => c.addEventListener("mousemove", e => {
    const r = c.getBoundingClientRect();
    c.style.setProperty("--mx", e.clientX - r.left + "px"); c.style.setProperty("--my", e.clientY - r.top + "px");
  }));

  /* ---------- Discord ---------- */
  $$("[data-discord]").forEach(a => a.href = C.discord || "#");

  /* ---------- tarjetas vivas ---------- */
  const bento = $(".bento");
  // FPS
  const fpsEl = $("#fps"), spark = $("#spark"), hist = Array.from({ length: 40 }, () => 144);
  // overlays
  let tSec = 93; const ovt = $("#ovt"), ovbar = $("#ovbar"), keys = $$(".keys kbd");
  const seq = ["w", "w", "a", "w", "d", "s", "a", "w", "w", "d"]; let ki = 0;
  // perfiles
  const games = $$(".games span"); let gi = 0;
  // buscador
  const QUERIES = [["sensibilidad", "Sensibilidad › cm/360", "Sensibilidad › Pasar a otro juego"],
    ["color de la mira", "Diseño › Color", "Diseño › Contorno"],
    ["fps", "Overlays › FPS reales", "Overlays › Posición del FPS"],
    ["tema", "Ajustes › Tema de color", "Ajustes › Fondo animado"]];
  let qi = 0, qc = 0, qdir = 1, qwait = 0;
  const stype = $("#stype"), sres = $(".sres");
  // cm/360
  const cm = $("#cm"); const CMS = [34.6, 41.2, 27.9, 52.0, 30.5]; let ci = 0;

  let tick = 0;
  setInterval(() => {
    if (reduce || document.hidden || !visible(bento)) return;
    tick++;
    // FPS cada 250 ms
    const v = Math.round(141 + Math.random() * 8 - (Math.random() < .06 ? 18 : 0));
    fpsEl.textContent = v; hist.push(v); hist.shift();
    spark.setAttribute("d", hist.map((h, i) => `${i ? "L" : "M"}${(i / (hist.length - 1)) * 200} ${50 - (h - 110) * 1.2}`).join(" "));
    // teclas
    keys.forEach(k => k.classList.remove("on"));
    if (tick % 2) { const k = keys.find(x => x.dataset.k === seq[ki++ % seq.length]); k && k.classList.add("on"); }
    // temporizador cada segundo
    if (tick % 4 === 0) {
      tSec = tSec <= 0 ? 93 : tSec - 1;
      ovt.textContent = `${Math.floor(tSec / 60)}:${String(tSec % 60).padStart(2, "0")}`;
      ovbar.style.width = (tSec / 93) * 100 + "%";
    }
    // perfiles cada 1,5 s
    if (tick % 6 === 0) { games.forEach((g, i) => g.classList.toggle("on", i === gi)); gi = (gi + 1) % games.length; }
    // cm/360 cada 2,5 s
    if (tick % 10 === 0) { ci = (ci + 1) % CMS.length; cm.textContent = CMS[ci].toFixed(1).replace(".", ","); }
    // escribir en el buscador
    if (qwait > 0) { qwait--; return; }
    const q = QUERIES[qi][0];
    qc += qdir;
    stype.textContent = q.slice(0, qc);
    if (qc >= q.length) { $("#sres1").textContent = QUERIES[qi][1]; $("#sres2").textContent = QUERIES[qi][2]; sres.classList.add("show"); qdir = -1; qwait = 10; }
    else if (qc <= 0) { sres.classList.remove("show"); qdir = 1; qi = (qi + 1) % QUERIES.length; qwait = 2; }
  }, 250);
  games[0] && games[0].classList.add("on");

  /* ---------- galería ---------- */
  const CAPS = { inicio: "Todo a mano desde la pantalla de inicio", miras: "Más de 50 miras listas: un clic y puesta",
    diseno: "Diseña tu mira y mírala en directo", overlays: "Temporizadores, FPS reales y teclas en pantalla",
    sensibilidad: "Calcula tus cm/360 y encuentra tu sensibilidad", logros: "Estadísticas y 28 logros",
    buscador: "Buscador Ctrl+K: te lleva a cualquier ajuste" };
  const gImg = $("#gal-img"), gCap = $("#gal-cap"), tabs = $$(".tab"), tpill = $(".tab-pill");
  function movePill() {
    const t = $(".tab.on"); if (!t) return;
    Object.assign(tpill.style, { left: t.offsetLeft + "px", top: t.offsetTop + "px", width: t.offsetWidth + "px", height: t.offsetHeight + "px" });
  }
  addEventListener("resize", movePill); addEventListener("load", movePill); movePill();
  let galPreloaded = false;
  tabs.forEach(t => t.addEventListener("click", () => {
    if (!galPreloaded) { galPreloaded = true; Object.keys(CAPS).forEach(k => { const i = new Image(); i.src = `assets/img/${k}.webp`; }); }
    if (t.classList.contains("on")) return;
    tabs.forEach(x => x.classList.toggle("on", x === t)); movePill();
    gImg.classList.add("swap");
    setTimeout(() => { gImg.src = `assets/img/${t.dataset.img}.webp`; gCap.textContent = CAPS[t.dataset.img]; }, 250);
    gImg.onload = () => requestAnimationFrame(() => gImg.classList.remove("swap"));
  }));

  /* ---------- reproductor del tutorial ---------- */
  const player = $("#player"), vid = $("#vid"), fill = $("#fill"), bar = $("#bar"), tm = $("#time"), pp = $("#pp");
  const chapters = $$("#chapters button");
  const fmt = s => isFinite(s) ? `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}` : "0:00";
  const setIcon = playing => pp.innerHTML = `<svg><use href="#i-${playing ? "pause" : "play"}"/></svg>`;
  function toggle() { vid.paused ? vid.play() : vid.pause(); }
  $("#play-big").addEventListener("click", toggle);
  pp.addEventListener("click", toggle);
  vid.addEventListener("click", toggle);
  vid.addEventListener("play", () => { player.classList.add("playing"); setIcon(true); });
  vid.addEventListener("pause", () => { player.classList.remove("playing"); setIcon(false); });
  function marks() { $("#marks").innerHTML = chapters.map(c => `<i style="left:${(+c.dataset.t / vid.duration) * 100}%"></i>`).join(""); }
  vid.addEventListener("loadedmetadata", marks); if (vid.readyState >= 1) marks();
  vid.addEventListener("timeupdate", () => {
    fill.style.width = (vid.currentTime / (vid.duration || 1)) * 100 + "%";
    tm.textContent = `${fmt(vid.currentTime)} / ${fmt(vid.duration)}`;
    let cur = 0;
    chapters.forEach((c, i) => { if (vid.currentTime + .05 >= +c.dataset.t) cur = i; });
    chapters.forEach((c, i) => c.classList.toggle("on", i === cur && vid.currentTime > 0));
  });
  bar.addEventListener("click", e => { const r = bar.getBoundingClientRect(); vid.currentTime = (e.clientX - r.left) / r.width * (vid.duration || 0); });
  chapters.forEach(c => c.addEventListener("click", () => { vid.currentTime = +c.dataset.t; vid.play(); player.scrollIntoView({ behavior: "smooth", block: "center" }); }));
  $("#fs").addEventListener("click", () => document.fullscreenElement ? document.exitFullscreen() : player.requestFullscreen?.());

  /* ---------- descarga: siempre la última versión (GitHub Releases) ---------- */
  const dls = $$("[data-dl]");
  const setVersion = v => { v = String(v).replace(/^v/i, ""); if (v) $$("[data-version]").forEach(e => e.textContent = v); };
  setVersion(C.versionDeRespaldo || "");
  dls.forEach(a => { a.href = C.descargaDeRespaldo || a.getAttribute("href"); a.setAttribute("download", ""); });
  if (C.githubRepo) fetch(`https://api.github.com/repos/${C.githubRepo}/releases/latest`, { headers: { Accept: "application/vnd.github+json" } })
    .then(r => r.ok ? r.json() : Promise.reject(r.status))
    .then(rel => {
      const as = rel.assets || [];
      const a = as.find(x => /instalador.*\.zip$/i.test(x.name)) || as.find(x => /setup.*\.exe$/i.test(x.name)) || as.find(x => /\.zip$/i.test(x.name)) || as[0];
      setVersion(rel.tag_name || rel.name || "");
      if (a) dls.forEach(b => { b.href = a.browser_download_url; b.removeAttribute("download"); });
    }).catch(() => { /* sin release: se usa la descarga de respaldo */ });
  dls.forEach(b => b.addEventListener("click", () => setTimeout(() => toast("¡Descarga en marcha! 💎 Mira el vídeo de instalación de abajo"), 500)));

  /* ---------- sugerencias y bugs ---------- */
  const form = $("#report"), drop = $("#drop"), input = $("#files"), thumbs = $("#thumbs"), msg = $("#form-msg");
  const MAXN = C.maxAdjuntos || 6, MAXMB = C.maxMB || 50;
  $("#max-n").textContent = MAXN; $("#max-mb").textContent = MAXMB;
  let tipo = "sugerencia", files = [];
  const PH = {
    sugerencia: ["Ej.: Que se pueda elegir la mira por color", "Cuéntamelo con detalle", "¿Qué te gustaría añadir o cambiar? Cuanto más detalle, mejor."],
    bug: ["Ej.: La mira desaparece al abrir Fortnite", "¿Qué ha pasado?", "1. Qué estabas haciendo\n2. Qué esperabas que pasara\n3. Qué pasó en realidad"],
  };
  function setTipo(t) {
    tipo = t;
    $$(".seg button").forEach(b => b.classList.toggle("on", b.dataset.tipo === t));
    form.classList.toggle("bug", t === "bug");
    form.titulo.placeholder = PH[t][0]; $("#desc-label").textContent = PH[t][1]; form.descripcion.placeholder = PH[t][2];
  }
  $$(".seg button").forEach(b => b.addEventListener("click", () => setTipo(b.dataset.tipo)));
  setTipo("sugerencia");

  function addFiles(list) {
    for (const f of list) {
      if (files.length >= MAXN) { toast(`Máximo ${MAXN} archivos`); break; }
      if (!/^(image|video)\//.test(f.type)) { toast(`«${f.name}» no es una foto ni un vídeo`); continue; }
      if (f.size > MAXMB * 1048576) { toast(`«${f.name}» pesa más de ${MAXMB} MB`); continue; }
      files.push(f);
    }
    renderThumbs();
  }
  function renderThumbs() {
    thumbs.innerHTML = "";
    files.forEach((f, i) => {
      const d = document.createElement("div"); d.className = "thumb";
      const url = URL.createObjectURL(f);
      d.innerHTML = (f.type.startsWith("video") ? `<video src="${url}" muted></video><span class="tag">VÍDEO</span>` : `<img src="${url}" alt="">`)
        + `<button type="button" class="x" aria-label="Quitar"><svg><use href="#i-x"/></svg></button>`;
      d.querySelector(".x").onclick = () => { files.splice(i, 1); renderThumbs(); };
      thumbs.appendChild(d);
    });
  }
  drop.addEventListener("click", () => input.click());
  drop.addEventListener("keydown", e => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); input.click(); } });
  input.addEventListener("change", () => { addFiles(input.files); input.value = ""; });
  ["dragenter", "dragover"].forEach(ev => drop.addEventListener(ev, e => { e.preventDefault(); drop.classList.add("over"); }));
  ["dragleave", "drop"].forEach(ev => drop.addEventListener(ev, e => { e.preventDefault(); drop.classList.remove("over"); }));
  drop.addEventListener("drop", e => addFiles(e.dataTransfer.files));
  document.addEventListener("paste", e => { if (form.contains(document.activeElement) && e.clipboardData.files.length) addFiles(e.clipboardData.files); });

  let db = null;
  function getDb() {
    if (db) return db;
    if (!C.supabaseUrl || !C.supabaseAnonKey || !window.supabase) return null;
    db = window.supabase.createClient(C.supabaseUrl, C.supabaseAnonKey, { auth: { persistSession: false } });
    return db;
  }
  const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0; return (c === "x" ? r : (r & 3 | 8)).toString(16); }));
  function setMsg(t, cls) { msg.textContent = t; msg.className = "form-msg " + (cls || ""); }
  function bad(el) { el.classList.remove("bad"); void el.offsetWidth; el.classList.add("bad"); el.focus(); }
  [form.titulo, form.descripcion].forEach(el => el.addEventListener("input", () => el.classList.remove("bad")));

  // Soporte prioritario: la app abre la web con ?premium=CLAVE
  const qs = new URLSearchParams(location.search);
  const premKey = (qs.get("premium") || sessionStorage.getItem("zx_prem") || "").toUpperCase().replace(/[^A-Z0-9-]/g, "").slice(0, 40);
  if (premKey) {
    sessionStorage.setItem("zx_prem", premKey);
    const note = document.createElement("div");
    note.className = "prem-note";
    note.textContent = "⭐ Soporte prioritario Premium: tu mensaje sale el primero en la lista.";
    form.insertBefore(note, form.querySelector(".field"));
    if (qs.get("v") && form.version_app) form.version_app.value = qs.get("v").slice(0, 20);
    if (qs.has("premium")) history.replaceState(null, "", location.pathname + location.hash);
  }

  form.addEventListener("submit", async e => {
    e.preventDefault();
    if (form.web.value) return;                           // trampa para bots
    if (Date.now() - (window.__zxT0 || 0) < 4000) return setMsg("Un segundo… revisa el mensaje y vuelve a darle a Enviar", "err");   // los bots envían al instante
    const titulo = form.titulo.value.trim(), descripcion = form.descripcion.value.trim();
    if (titulo.length < 3) { bad(form.titulo); return setMsg("Ponle un título (mínimo 3 letras)", "err"); }
    if (descripcion.length < 5) { bad(form.descripcion); return setMsg("Cuéntame un poco más", "err"); }
    const last = +localStorage.getItem("zx_last_report") || 0;
    if (Date.now() - last < 60000) return setMsg("Espera un minuto antes de enviar otro 🙏", "err");
    const client = getDb();
    if (!client) return setMsg("La base de datos aún no está conectada. Mientras tanto, cuéntamelo en el Discord.", "err");

    const btn = $("#send"), prog = $("#progress"), bar = prog.firstElementChild;
    btn.disabled = true; btn.querySelector("span").textContent = "Enviando…";
    prog.hidden = false; bar.style.width = "4%"; setMsg("");
    const id = uuid(), adjuntos = [];
    try {
      for (let i = 0; i < files.length; i++) {
        const f = files[i];
        const ext = (f.name.split(".").pop() || "bin").toLowerCase().replace(/[^a-z0-9]/g, "").slice(0, 5);
        const path = `${id}/${i + 1}.${ext}`;
        setMsg(`Subiendo ${i + 1} de ${files.length}…`);
        const { error } = await client.storage.from("adjuntos").upload(path, f, { contentType: f.type, upsert: false });
        if (error) throw new Error("adjunto: " + error.message);
        adjuntos.push({ path, nombre: f.name.slice(0, 120), tipo: f.type, bytes: f.size });
        bar.style.width = 8 + 80 * (i + 1) / files.length + "%";
      }
      const row = {
        id, tipo, titulo, descripcion,
        version_app: tipo === "bug" ? form.version_app.value.trim().slice(0, 20) || null : null,
        windows: tipo === "bug" ? form.windows.value : null,
        contacto: form.contacto.value.trim().slice(0, 100) || null,
        adjuntos, navegador: navigator.userAgent.slice(0, 300),
      };
      if (premKey) row.clave = premKey;
      let { error } = await client.from("reportes").insert(row);
      if (error && premKey && /clave/.test(error.message)) {   // la columna aún no existe en Supabase
        delete row.clave; row.titulo = "⭐ " + row.titulo; ({ error } = await client.from("reportes").insert(row));
      }
      if (error) throw new Error(error.message);
      bar.style.width = "100%";
      localStorage.setItem("zx_last_report", Date.now());
      setMsg(tipo === "bug" ? "¡Bug enviado! Gracias, lo reviso lo antes posible 🛠️" : "¡Sugerencia enviada! Gracias por la idea 💎", "ok");
      confetti();
      form.reset(); files = []; renderThumbs(); setTipo(tipo);
    } catch (err) {
      console.error(err);
      const em = String(err && err.message);
      setMsg(/demasiadas_peticiones|429|demasiados_reportes/.test(em) ? "Has enviado muchos reportes seguidos. Espera un rato y vuelve a probar 🙏"
           : /spam/.test(em) ? "El mensaje tiene demasiados enlaces." : "No se ha podido enviar. Prueba otra vez o avísame por Discord.", "err");
    } finally {
      btn.disabled = false; btn.querySelector("span").textContent = "Enviar";
      setTimeout(() => { prog.hidden = true; bar.style.width = "0"; }, 1200);
    }
  });

  function confetti() {
    if (reduce) return;
    const r = $("#send").getBoundingClientRect(), cols = ["#c4b5fd", "#f0abfc", "#22d3ee", "#fbbf24", "#4ade80", "#ffffff"];
    for (let i = 0; i < 90; i++) {
      const p = document.createElement("i"); p.className = "confetti";
      p.style.background = cols[i % cols.length];
      document.body.appendChild(p);
      const x0 = r.left + r.width / 2, y0 = r.top, a = -Math.PI / 2 + (Math.random() - .5) * 1.8, v = 7 + Math.random() * 9;
      let x = x0, y = y0, vx = Math.cos(a) * v, vy = Math.sin(a) * v, rot = Math.random() * 360, life = 0;
      (function f() {
        life++; vy += .32; vx *= .985; x += vx; y += vy; rot += 9;
        p.style.transform = `translate(${x}px, ${y}px) rotate(${rot}deg)`; p.style.opacity = Math.max(0, 1 - life / 120);
        if (life < 120) requestAnimationFrame(f); else p.remove();
      })();
    }
  }
})();

/* ---------- 3.9: demo de TikTok Live y de la letra flotando ---------- */
(() => {
  const rows = document.getElementById("ttrows"), clock = document.getElementById("ttclock");
  if (rows) {
    const people = [["Luna 💜", 280], ["darkdani_07", 190], ["Mia ✨", 120], ["Kira", 60], ["Pablo", 25]];
    const med = ["#fbbf24", "#d1d5db", "#f59e0b"], els = {};
    people.forEach(([n], i) => {
      const r = document.createElement("div"); r.className = "tt-row";
      r.innerHTML = '<span class="n"></span><span class="av"></span><span class="nm"></span><span class="co"></span>';
      r.querySelector(".av").style.background = `hsl(${i * 67 % 360} 70% 55%)`;
      r.querySelector(".av").textContent = n[0].toUpperCase(); r.querySelector(".nm").textContent = n;
      rows.appendChild(r); els[n] = r;
    });
    const data = people.map(([n, c]) => ({ n, c }));
    const draw = () => {
      data.sort((a, b) => b.c - a.c);
      data.forEach((d, i) => {
        const r = els[d.n]; r.style.transform = `translateY(${i < 3 ? i * 32 : 200}px)`; r.style.opacity = i < 3 ? 1 : 0;
        const n = r.querySelector(".n"); n.textContent = i + 1; n.style.background = med[i] || "#666";
        r.querySelector(".co").textContent = "💎 " + d.c;
      });
    };
    draw();
    let left = 299;
    setInterval(() => {
      left = left <= 0 ? 299 : left - 1;
      clock.textContent = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, "0")}`;
      clock.classList.toggle("warn", left <= 10);
    }, 1000);
    setInterval(() => {
      const d = data[Math.floor(Math.random() * data.length)];
      d.c += [1, 1, 5, 5, 30, 99][Math.floor(Math.random() * 6)];
      const r = els[d.n]; r.classList.add("flash"); setTimeout(() => r.classList.remove("flash"), 700);
      draw();
    }, 1400);
  }
  const line = document.getElementById("lyrline"), nxt = document.getElementById("lyrnext");
  if (line) {
    const L = ["La letra flota encima del juego", "y se colorea mientras suena", "sincronizada con tu canción", "o con lo que suena en Spotify"];
    let i = 0, p = 0;
    setInterval(() => {
      p += 2.2;
      if (p > 112) {
        p = 0; i = (i + 1) % L.length; line.classList.add("out");
        setTimeout(() => { line.firstChild.textContent = L[i]; nxt.textContent = L[(i + 1) % L.length]; line.classList.remove("out"); }, 300);
      }
      line.firstChild.style.setProperty("--p", Math.min(100, p) + "%");
    }, 60);
  }
})();
