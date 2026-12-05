/* Zx_Crosshair 💎 · web */
(() => {
  "use strict";
  const C = window.ZX_CONFIG || {};
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const fine = matchMedia("(pointer: fine)").matches;

  /* ---------- aviso flotante ---------- */
  let toastT;
  function toast(msg) {
    const t = $("#toast");
    t.textContent = msg;
    t.classList.add("show");
    clearTimeout(toastT);
    toastT = setTimeout(() => t.classList.remove("show"), 3200);
  }

  /* ---------- estrellas ---------- */
  (function stars() {
    const cv = $("#stars"), ctx = cv.getContext("2d");
    let W, H, pts = [], dpr = Math.min(2, devicePixelRatio || 1), mx = 0, my = 0;
    function size() {
      W = cv.width = innerWidth * dpr; H = cv.height = innerHeight * dpr;
      const n = Math.round(innerWidth * innerHeight / 9000);
      pts = Array.from({ length: n }, () => ({ x: Math.random() * W, y: Math.random() * H, z: Math.random() * .8 + .2,
        r: Math.random() * 1.3 + .3, t: Math.random() * 6.28 }));
    }
    size(); addEventListener("resize", size);
    addEventListener("mousemove", e => { mx = (e.clientX / innerWidth - .5); my = (e.clientY / innerHeight - .5); }, { passive: true });
    let last = 0;
    function frame(ts) {
      requestAnimationFrame(frame);
      if (document.hidden || ts - last < 33) return; last = ts;
      ctx.clearRect(0, 0, W, H);
      const sy = scrollY * dpr * .15;
      for (const p of pts) {
        p.t += .03;
        const a = (.35 + .35 * Math.sin(p.t)) * p.z;
        const x = (p.x - mx * 30 * p.z * dpr + W) % W, y = ((p.y - sy * p.z - my * 30 * p.z * dpr) % H + H) % H;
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
    (function loop() { gx += (tx - gx) * .12; gy += (ty - gy) * .12; glow.style.transform = `translate(${gx - 260}px, ${gy - 260}px)`; requestAnimationFrame(loop); })();
  } else glow.style.display = "none";

  /* ---------- barra superior ---------- */
  const nav = $("#nav");
  const navLinks = $$(".links a");
  addEventListener("scroll", () => nav.classList.toggle("scrolled", scrollY > 30), { passive: true });
  const secObs = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) navLinks.forEach(a => a.classList.toggle("on", a.getAttribute("href") === "#" + e.target.id));
  }), { rootMargin: "-45% 0px -50% 0px" });
  $$("section[id]").forEach(s => secObs.observe(s));

  /* ---------- aparición al hacer scroll ---------- */
  $$(".features .reveal").forEach((el, i) => el.style.setProperty("--d", (i % 3) * .1 + "s"));
  $$(".stats .reveal").forEach((el, i) => el.style.setProperty("--d", i * .08 + "s"));
  const obs = new IntersectionObserver(es => es.forEach(e => {
    if (e.isIntersecting) { e.target.classList.add("in"); obs.unobserve(e.target); }
  }), { threshold: .14 });
  $$(".reveal").forEach(el => obs.observe(el));

  /* ---------- contadores ---------- */
  const cObs = new IntersectionObserver(es => es.forEach(e => {
    if (!e.isIntersecting) return;
    cObs.unobserve(e.target);
    const el = e.target, to = +el.dataset.count, suf = el.dataset.suffix || "", t0 = performance.now(), dur = 1600;
    if (!to) { el.textContent = "0" + suf; return; }
    (function step(t) {
      const k = Math.min(1, (t - t0) / dur), v = Math.round(to * (1 - Math.pow(1 - k, 4)));
      el.textContent = v + suf; if (k < 1) requestAnimationFrame(step);
    })(t0);
  }), { threshold: .6 });
  $$("[data-count]").forEach(el => cObs.observe(el));

  /* ---------- captura 3D que sigue al ratón ---------- */
  const tilt = $("[data-tilt]");
  if (tilt && fine && !reduce) {
    const vis = $(".hero-visual");
    vis.addEventListener("mousemove", e => {
      const r = vis.getBoundingClientRect(), x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
      tilt.style.setProperty("--ry", (x - .5) * 22 - 6 + "deg");
      tilt.style.setProperty("--rx", (.5 - y) * 16 + 4 + "deg");
      tilt.style.setProperty("--gx", x * 100 + "%"); tilt.style.setProperty("--gy", y * 100 + "%");
    });
    vis.addEventListener("mouseleave", () => { tilt.style.setProperty("--ry", "-14deg"); tilt.style.setProperty("--rx", "8deg"); });
  }

  /* ---------- botones magnéticos ---------- */
  if (fine && !reduce) $$(".magnetic").forEach(b => {
    b.addEventListener("mousemove", e => {
      const r = b.getBoundingClientRect();
      b.style.setProperty("--x", (e.clientX - r.left - r.width / 2) * .25 + "px");
      b.style.setProperty("--y", (e.clientY - r.top - r.height / 2) * .35 + "px");
    });
    b.addEventListener("mouseleave", () => { b.style.setProperty("--x", "0px"); b.style.setProperty("--y", "0px"); });
  });

  /* ---------- foco de luz en las tarjetas ---------- */
  $$("[data-spot]").forEach(c => c.addEventListener("mousemove", e => {
    const r = c.getBoundingClientRect();
    c.style.setProperty("--mx", e.clientX - r.left + "px"); c.style.setProperty("--my", e.clientY - r.top + "px");
  }));

  /* ---------- enlaces de Discord ---------- */
  $$("[data-discord]").forEach(a => a.href = C.discord || "#");

  /* ---------- galería ---------- */
  const CAPS = { en_juego: "La mira y los overlays encima de una partida", miras: "Más de 50 miras listas: un clic y puesta",
    diseno: "Diseña tu mira y mírala en directo", overlays: "Temporizadores, FPS reales y teclas en pantalla",
    sensibilidad: "Calcula tus cm/360 y encuentra tu sensibilidad perfecta", logros: "Estadísticas y 28 logros",
    buscador: "Buscador Ctrl+K: te lleva a cualquier ajuste" };
  const gImg = $("#gal-img"), gCap = $("#gal-cap");
  Object.keys(CAPS).forEach(k => { const i = new Image(); i.src = `assets/img/${k}.webp`; });
  $$(".tab").forEach(t => t.addEventListener("click", () => {
    if (t.classList.contains("on")) return;
    $$(".tab").forEach(x => x.classList.toggle("on", x === t));
    gImg.classList.add("swap");
    setTimeout(() => { gImg.src = `assets/img/${t.dataset.img}.webp`; gCap.textContent = CAPS[t.dataset.img]; }, 220);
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
  vid.addEventListener("loadedmetadata", () => {
    $("#marks").innerHTML = chapters.map(c => `<i style="left:${(+c.dataset.t / vid.duration) * 100}%"></i>`).join("");
  });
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

  /* ---------- última versión (GitHub Releases) ---------- */
  const repo = C.githubRepo;
  if (repo) $("#dl-all").href = `https://github.com/${repo}/releases`;
  else $("#dl-all").style.display = "none";
  const mb = n => (n / 1048576).toFixed(1).replace(".", ",") + " MB";
  const esc = s => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  function showVersion(v) {
    v = String(v).replace(/^v/i, "");
    $("#dl-version").textContent = v; $("#hero-version").textContent = "Versión " + v;
  }
  showVersion(C.versionDeRespaldo || "");
  if (repo) fetch(`https://api.github.com/repos/${repo}/releases/latest`, { headers: { Accept: "application/vnd.github+json" } })
    .then(r => r.ok ? r.json() : Promise.reject(r.status))
    .then(rel => {
      const assets = rel.assets || [];
      const a = assets.find(x => /instalador.*\.zip$/i.test(x.name)) || assets.find(x => /setup.*\.exe$/i.test(x.name))
        || assets.find(x => /\.zip$/i.test(x.name)) || assets[0];
      showVersion(rel.tag_name || rel.name || "");
      if (a) {
        const btn = $("#dl-btn");
        btn.href = a.browser_download_url;
        btn.removeAttribute("download");
        const d = new Date(rel.published_at);
        $("#dl-meta").textContent = `Windows 10 y 11 · ${mb(a.size)} · publicada el ${d.toLocaleDateString("es-ES", { day: "numeric", month: "long", year: "numeric" })}`;
      }
      if (rel.body && rel.body.trim()) {
        const lines = rel.body.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
        const items = lines.map(l => l.replace(/^[-*•]\s*/, "")).map(l => esc(l).replace(/\*\*(.+?)\*\*/g, "<b>$1</b>").replace(/`(.+?)`/g, "<code>$1</code>"));
        $("#dl-notes").innerHTML = "<ul>" + items.map(i => `<li>${i}</li>`).join("") + "</ul>";
      }
    }).catch(() => { /* sin release todavía: se usa la descarga de respaldo */ });
  $$("#dl-btn, #hero-download").forEach(b => b.addEventListener("click", () => {
    if (b.id === "dl-btn") setTimeout(() => toast("¡Descarga en marcha! Ahora mira el vídeo de instalación 👇"), 400);
  }));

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

  form.addEventListener("submit", async e => {
    e.preventDefault();
    if (form.web.value) return;                           // trampa para bots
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
      const { error } = await client.from("reportes").insert(row);
      if (error) throw new Error(error.message);
      bar.style.width = "100%";
      localStorage.setItem("zx_last_report", Date.now());
      setMsg(tipo === "bug" ? "¡Bug enviado! Gracias, lo reviso lo antes posible 🛠️" : "¡Sugerencia enviada! Gracias por la idea 💎", "ok");
      confetti();
      form.reset(); files = []; renderThumbs(); setTipo(tipo);
    } catch (err) {
      console.error(err);
      setMsg("No se ha podido enviar. Prueba otra vez o avísame por Discord.", "err");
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
