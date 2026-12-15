(() => {
  const DEF = { color: "#00FFFF", opacity: 1, lines: true, length: 6, thickness: 2, gap: 3, t_style: false, vertical: true,
    outer_lines: false, outer_length: 2, outer_thickness: 2, outer_gap: 10, dot: false, dot_size: 2,
    circle: false, circle_radius: 12, circle_thickness: 1, outline: true, outline_thickness: 1, outline_color: "#000000" };
  const $ = s => document.querySelector(s);
  const toast = t => { const el = $("#toast"); el.textContent = t; el.classList.add("on"); clearTimeout(toast.t); toast.t = setTimeout(() => el.classList.remove("on"), 2200); };
  let code = decodeURIComponent(location.hash.slice(1)).trim().replace(/^MF1:/i, "");
  let cfg = null;
  try {
    if (!/^[A-Za-z0-9_-]+$/.test(code)) throw 0;
    const b64 = code.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((code.length + 3) % 4);
    const bin = atob(b64), bytes = Uint8Array.from(bin, c => c.charCodeAt(0));
    const data = JSON.parse(new TextDecoder().decode(bytes));
    if (typeof data !== "object" || Array.isArray(data)) throw 0;
    cfg = Object.assign({}, DEF);
    for (const k in DEF) if (k in data && typeof data[k] === typeof DEF[k]) cfg[k] = data[k];
    for (const k of ["color", "outline_color"]) if (!/^#[0-9a-fA-F]{6}$/.test(cfg[k])) cfg[k] = DEF[k];
  } catch (_) {
    $("#title").textContent = "Enlace no válido 😕";
    $("#sub").textContent = "Este enlace de mira está roto o incompleto. Pide que te lo vuelvan a pasar.";
    $("#sub").className = "err";
    $("#open").remove(); $("#copy").remove();
    return;
  }
  const n = (v, lo, hi) => Math.max(lo, Math.min(hi, Math.round(+v || 0)));
  $("#open").href = "zxcrosshair://import/" + code;
  $("#copy").addEventListener("click", async () => {
    try { await navigator.clipboard.writeText("MF1:" + code); toast("Código copiado ✓"); }
    catch (_) { prompt("Copia el código:", "MF1:" + code); }
  });
  $("#open").addEventListener("click", () => setTimeout(() => { if (document.hasFocus()) toast("¿No se abrió? Instala o actualiza la app, o copia el código"); }, 1600));

  const BGS = [["linear-gradient(160deg,#6b7f96,#3c4a5c 55%,#2a3140)", "#5a6b80"], ["#111", "#111"], ["linear-gradient(160deg,#dfe9f3,#b8c6d6)", "#dfe9f3"], ["linear-gradient(160deg,#5b7a3a,#2f4a22)", "#4a6a30"], ["linear-gradient(160deg,#d9b27c,#9c7444)", "#c9a06a"]];
  BGS.forEach(([bg, sw], i) => {
    const b = document.createElement("button"); b.type = "button"; b.style.background = sw; b.className = i ? "" : "on";
    b.setAttribute("aria-label", "Fondo " + (i + 1));
    b.addEventListener("click", () => { document.querySelectorAll(".bgs button").forEach(x => x.classList.remove("on")); b.classList.add("on"); $(".prev").style.background = bg; });
    $("#bgs").appendChild(b);
  });

  // dibujo en píxeles reales (el lienzo se amplía ×2 con CSS, igual que en la app)
  const cv = $("#cv"), g = cv.getContext("2d"), C = 55;
  const rects = [];
  const bar = (gap, len, th, vert) => {
    if (len <= 0 || th <= 0) return;
    const h = Math.floor(th / 2), o = th - h;
    rects.push([C + gap, C - h, len, th], [C - gap - len, C - h, len, th]);
    if (vert) { rects.push([C - h, C + gap, th, len]); if (!cfg.t_style) rects.push([C - h, C - gap - len, th, len]); }
  };
  if (cfg.lines) bar(n(cfg.gap, -20, 40), n(cfg.length, 0, 40), n(cfg.thickness, 1, 20), cfg.vertical);
  if (cfg.outer_lines) bar(n(cfg.outer_gap, -20, 50), n(cfg.outer_length, 0, 40), n(cfg.outer_thickness, 1, 20), cfg.vertical);
  if (cfg.dot) { const s = n(cfg.dot_size, 1, 20), h = Math.floor(s / 2); rects.push([C - h, C - h, s, s]); }
  g.globalAlpha = Math.max(0.2, Math.min(1, +cfg.opacity || 1));
  if (cfg.outline) {
    const t = n(cfg.outline_thickness, 1, 6); g.fillStyle = cfg.outline_color;
    rects.forEach(([x, y, w, h]) => g.fillRect(x - t, y - t, w + 2 * t, h + 2 * t));
    if (cfg.circle) { g.strokeStyle = cfg.outline_color; g.lineWidth = n(cfg.circle_thickness, 1, 10) + 2 * t; g.beginPath(); g.arc(C, C, n(cfg.circle_radius, 2, 50), 0, 7); g.stroke(); }
  }
  g.fillStyle = cfg.color; rects.forEach(([x, y, w, h]) => g.fillRect(x, y, w, h));
  if (cfg.circle) { g.strokeStyle = cfg.color; g.lineWidth = n(cfg.circle_thickness, 1, 10); g.beginPath(); g.arc(C, C, n(cfg.circle_radius, 2, 50), 0, 7); g.stroke(); }
})();
