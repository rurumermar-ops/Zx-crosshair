/* Zx_Crosshair 💎 · panel de admin */
(() => {
  "use strict";
  const C = window.ZX_CONFIG || {};
  const $ = s => document.querySelector(s);
  const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const ESTADOS = { nuevo: "Nuevo", visto: "Visto", en_proceso: "En proceso", arreglado: "Arreglado", descartado: "Descartado" };
  let toastT;
  const toast = m => { const t = $("#toast"); t.textContent = m; t.classList.add("show"); clearTimeout(toastT); toastT = setTimeout(() => t.classList.remove("show"), 2600); };

  if (!C.supabaseUrl || !C.supabaseAnonKey || !window.supabase) { $("#setup").hidden = false; return; }
  // Siempre se pide email y contraseña: la sesión solo vive mientras esta pestaña está abierta y nunca se guarda.
  try { Object.keys(localStorage).filter(k => k.startsWith("sb-") && k.includes("auth")).forEach(k => localStorage.removeItem(k)); } catch (_) {}
  const db = window.supabase.createClient(C.supabaseUrl, C.supabaseAnonKey,
    { auth: { persistSession: false, autoRefreshToken: true, detectSessionInUrl: false } });
  let rows = [];

  async function start() {
    $("#login").hidden = false;
    setTimeout(() => { const em = $("#login [name=email]"); if (em) em.focus(); }, 300);
  }

  $("#login").addEventListener("submit", async e => {
    e.preventDefault();
    const f = e.target, m = $("#login-msg");
    m.textContent = "";
    const { error } = await db.auth.signInWithPassword({ email: f.email.value.trim(), password: f.password.value });
    if (error) { m.textContent = "Email o contraseña incorrectos"; return; }
    enter();
  });
  $("#logout").addEventListener("click", async () => { await db.auth.signOut(); location.reload(); });
  $("#reload").addEventListener("click", load);
  ["#q", "#f-tipo", "#f-estado"].forEach(s => $(s).addEventListener("input", render));

  async function enter() {
    $("#login").hidden = true; $("#logout").hidden = false; $("#dash").hidden = false;
    await load();
    setInterval(load, 60000);
  }

  /* ---------- pestañas ---------- */
  document.querySelectorAll("#tabsw button").forEach(b => b.addEventListener("click", () => {
    document.querySelectorAll("#tabsw button").forEach(x => x.classList.toggle("on", x === b));
    ["rep", "keys", "users"].forEach(t => { $("#tab-" + t).hidden = b.dataset.tab !== t; });
    if (b.dataset.tab === "keys") { loadKeys(); if (!users.length) loadUsers(true); }
    if (b.dataset.tab === "users") loadUsers();
  }));

  /* ---------- claves premium ---------- */
  let keys = [];
  const ABC = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";       // sin O/0 ni I/1 para que no se confundan
  function newKey() {
    const out = [];
    while (out.length < 12) {
      const b = crypto.getRandomValues(new Uint8Array(16));
      for (const x of b) if (x < 256 - (256 % ABC.length) && out.length < 12) out.push(ABC[x % ABC.length]);
    }
    return "ZX-" + out.slice(0, 4).join("") + "-" + out.slice(4, 8).join("") + "-" + out.slice(8).join("");
  }
  const kState = k => k.revocada ? "revocada" : !k.usada ? "libre"
    : (k.duracion_dias && new Date(k.usada_en).getTime() + k.duracion_dias * 864e5 < Date.now()) ? "caducada" : "usada";
  const K_NAMES = { libre: "Sin usar", usada: "En uso", revocada: "Revocada", caducada: "Caducada" };
  const fdate = d => d ? new Date(d).toLocaleString("es-ES", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }) : "";

  async function loadKeys() {
    const { data, error } = await db.from("claves").select("*").order("creada", { ascending: false }).limit(2000);
    const missing = error && (error.code === "42P01" || error.code === "PGRST205" || /claves/.test(error.message));
    $("#ksetup").hidden = !missing;
    $("#gen").hidden = !!missing;
    if (error) { if (!missing) toast("Error: " + error.message); return false; }
    keys = data; renderKeys();
    return true;
  }
  // asistente para crear la tabla de claves en Supabase
  const ref = (C.supabaseUrl.match(/https:\/\/([a-z0-9]+)\.supabase\.co/) || [])[1];
  $("#kopen").href = ref ? "https://supabase.com/dashboard/project/" + ref + "/sql/new" : "https://supabase.com/dashboard";
  document.querySelectorAll("[data-sqlopen]").forEach(a => { a.href = $("#kopen").href; });
  document.querySelectorAll("[data-sqlcopy]").forEach(b => b.addEventListener("click", () => $("#kcopy").click()));
  $("#kcopy").addEventListener("click", async () => {
    try {
      const sql = await (await fetch("supabase_premium.sql", { cache: "no-store" })).text();
      await navigator.clipboard.writeText(sql);
      toast("Código copiado ✓ Ahora abre Supabase y pégalo");
    } catch (_) { toast("No se pudo copiar. Abre supabase_premium.sql en el repo y cópialo a mano"); }
  });
  $("#kcheck").addEventListener("click", async () => {
    if (await loadKeys()) toast("¡Listo! Ya puedes crear claves Premium 🔑");
    else toast("Todavía no está. ¿Pulsaste Run y salió Success?");
  });

  function renderKeys() {
    const st = keys.map(kState);
    $("#kk-total").textContent = keys.length;
    $("#kk-libre").textContent = st.filter(x => x === "libre").length;
    $("#kk-usada").textContent = st.filter(x => x === "usada").length;
    $("#kk-rev").textContent = st.filter(x => x === "revocada").length;
    $("#kk-cad").textContent = st.filter(x => x === "caducada").length;
    const q = $("#kq").value.trim().toLowerCase(), f = $("#kf").value;
    const list = keys.filter((k, i) => (!f || st[i] === f) && (!q || (k.clave + " " + (k.nota || "")).toLowerCase().includes(q)));
    $("#klist").innerHTML = list.length ? list.map((k, i) => {
      const s = kState(k);
      const dur = k.duracion_dias ? `${k.duracion_dias} días` : "para siempre";
      const hasta = k.usada && k.duracion_dias ? ` · hasta el ${fdate(new Date(new Date(k.usada_en).getTime() + k.duracion_dias * 864e5))}` : "";
      return `<div class="krow" style="animation-delay:${Math.min(i, 12) * 25}ms">
        <div><code>${esc(k.clave)}</code> <span class="badge b-${s}">${K_NAMES[s]}</span>
          <div class="sub2">${k.cuenta_id ? "👤 " + esc((users.find(u => u.id === k.cuenta_id) || {}).usuario || "cuenta") + " · " : ""}${esc(k.nota || "Sin nota")} · Premium ${dur} · creada ${fdate(k.creada)}${k.usada ? ` · canjeada ${fdate(k.usada_en)}${hasta}` : ""}</div></div>
        <div class="acts">
          <button class="mini-btn" data-act="copy" data-id="${k.id}">Copiar</button>
          <button class="mini-btn" data-act="rev" data-id="${k.id}">${k.revocada ? "Reactivar" : "Revocar"}</button>
          ${k.usada && !k.revocada ? `<button class="mini-btn" data-act="free" data-id="${k.id}" title="Deja que se use en otro ordenador">Liberar</button>` : ""}
          <button class="mini-btn del" data-act="del" data-id="${k.id}">Borrar</button>
        </div></div>`;
    }).join("") : `<div class="empty">Todavía no hay claves. Genera la primera arriba 🔑</div>`;
  }
  // código del rol Premium en Discord: «ZXP-» + 8 primeras letras de sha256("zx-discord|" + clave)
  async function discordCode(clave) {
    const h = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("zx-discord|" + clave));
    return "ZXP-" + [...new Uint8Array(h)].map(b => b.toString(16).padStart(2, "0")).join("").slice(0, 8).toUpperCase();
  }
  $("#dverify").addEventListener("submit", async e => {
    e.preventDefault();
    const out = $("#dv-out"), c = e.target.c.value.trim().toUpperCase();
    if (!/^ZXP-[0-9A-F]{8}$/.test(c)) { out.className = "dv-out bad"; out.textContent = "Tiene que ser ZXP- y 8 letras/números"; return; }
    if (!keys.length) await loadKeys();
    for (const k of keys) {
      if (await discordCode(k.clave) === c) {
        const s = kState(k);
        out.className = "dv-out " + (s === "usada" ? "ok" : "bad");
        out.textContent = s === "usada" ? `✅ Válido: clave ${k.clave} (${k.nota || "sin nota"}) en uso. Dale el rol Premium 👑`
          : `⚠️ Es de la clave ${k.clave}, pero está «${K_NAMES[s]}». No le des el rol.`;
        return;
      }
    }
    out.className = "dv-out bad"; out.textContent = "❌ Ese código no es de ninguna clave";
  });
  $("#kq").addEventListener("input", renderKeys); $("#kf").addEventListener("input", renderKeys);
  $("#kreload").addEventListener("click", loadKeys);
  $("#klist").addEventListener("click", async e => {
    const b = e.target.closest("button[data-act]"); if (!b) return;
    const k = keys.find(x => x.id === b.dataset.id); if (!k) return;
    if (b.dataset.act === "copy") { await navigator.clipboard.writeText(k.clave); toast("Clave copiada ✓"); return; }
    let res;
    if (b.dataset.act === "rev") res = await db.from("claves").update({ revocada: !k.revocada }).eq("id", k.id);
    if (b.dataset.act === "free") {
      if (!confirm("¿Liberar la clave? Quien la usa perderá el Premium la próxima vez que abra la app y la clave se podrá volver a usar.")) return;
      res = await db.from("claves").update({ usada: false, usada_en: null, dispositivo: null, cuenta_id: null }).eq("id", k.id);
    }
    if (b.dataset.act === "del") {
      if (!confirm("¿Borrar la clave para siempre? Si alguien la está usando, perderá el Premium.")) return;
      res = await db.from("claves").delete().eq("id", k.id);
    }
    if (res && res.error) return toast("Error: " + res.error.message);
    toast("Hecho ✓"); loadKeys();
  });
  $("#gen").addEventListener("submit", async e => {
    e.preventDefault();
    const f = e.target, n = Math.max(1, Math.min(50, +f.n.value || 1));
    const rows = Array.from({ length: n }, () => ({ clave: newKey(), duracion_dias: f.dias.value ? +f.dias.value : null, nota: f.nota.value.trim() || null }));
    const { error } = await db.from("claves").insert(rows);
    if (error) { if (/claves/.test(error.message)) { $("#ksetup").hidden = false; return toast("Antes haz el paso de Supabase de arriba"); } return toast("Error: " + error.message); }
    $("#newkeys-txt").textContent = rows.map(r => r.clave).join("\n");
    $("#newkeys").classList.remove("show"); void $("#newkeys").offsetWidth; $("#newkeys").classList.add("show");
    toast(n === 1 ? "Clave creada 🔑" : `${n} claves creadas 🔑`);
    loadKeys();
  });
  $("#copyall").addEventListener("click", async () => { await navigator.clipboard.writeText($("#newkeys-txt").textContent); toast("Copiadas ✓"); });


  /* ---------- usuarios (cuentas de la app 4.1) ---------- */
  let users = [], cfg = null;
  const vnum = v => String(v || "0").split(/[^0-9]+/).filter(Boolean).map(Number);
  const vcmp = (a, b) => { const x = vnum(a), y = vnum(b); for (let i = 0; i < Math.max(x.length, y.length); i++) { const d = (x[i] || 0) - (y[i] || 0); if (d) return d; } return 0; };
  const ago = d => {
    if (!d) return "nunca";
    const m = (Date.now() - new Date(d).getTime()) / 6e4;
    if (m < 2) return "ahora mismo"; if (m < 60) return `hace ${Math.round(m)} min`;
    if (m < 1440) return `hace ${Math.round(m / 60)} h`; if (m < 43200) { const d = Math.round(m / 1440); return d <= 1 ? "ayer" : `hace ${d} días`; }
    return fdate(d);
  };
  // Premium de una cuenta = sus claves en uso (la que dure más)
  function uPrem(u) {
    const ks = keys.filter(k => k.cuenta_id === u.id && kState(k) === "usada");
    if (!ks.length) return null;
    if (ks.some(k => !k.duracion_dias)) return { forever: true };
    return { until: new Date(Math.max(...ks.map(k => new Date(k.usada_en).getTime() + k.duracion_dias * 864e5))) };
  }
  const uOld = u => !!(cfg && cfg.ultima_version && u.version_app && vcmp(u.version_app, cfg.ultima_version) < 0);

  async function loadUsers(quiet) {
    const [r1, r2] = await Promise.all([
      db.from("cuentas").select("id,usuario,email,creada,ultimo_acceso,version_app,dispositivo,bloqueada,datos_fecha").order("creada", { ascending: false }).limit(5000),
      db.from("app_config").select("*").eq("id", 1)]);
    const err = r1.error || r2.error;
    const missing = err && (err.code === "42P01" || err.code === "PGRST205" || /cuentas|app_config/.test(err.message));
    $("#usetup").hidden = !missing;
    $("#vform").hidden = !!missing;
    if (err) { if (!missing && !quiet) toast("Error: " + err.message); return false; }
    users = r1.data; cfg = (r2.data || [])[0] || { id: 1 };
    if (!keys.length) await loadKeys();
    fillCfg(); renderUsers(); if (!$("#tab-keys").hidden) renderKeys();
    return true;
  }
  function fillCfg() {
    const f = $("#vform");
    f.ultima_version.value = cfg.ultima_version || "";
    f.version_minima.value = cfg.version_minima || "";
    f.descarga.value = cfg.descarga || "";
    f.novedades.value = (Array.isArray(cfg.novedades) ? cfg.novedades : []).join("\n");
  }
  function renderUsers() {
    const prem = users.map(uPrem);
    $("#uk-total").textContent = users.length;
    $("#uk-prem").textContent = prem.filter(Boolean).length;
    $("#uk-act").textContent = users.filter(u => u.ultimo_acceso && Date.now() - new Date(u.ultimo_acceso) < 7 * 864e5).length;
    $("#uk-old").textContent = users.filter(uOld).length;
    $("#uk-blk").textContent = users.filter(u => u.bloqueada).length;
    // cuántos usan cada versión
    const cnt = {};
    users.forEach(u => { const v = u.version_app || "?"; cnt[v] = (cnt[v] || 0) + 1; });
    $("#vbars").innerHTML = Object.keys(cnt).sort((a, b) => vcmp(b, a)).map(v =>
      `<span class="${v !== "?" && cfg.ultima_version && vcmp(v, cfg.ultima_version) < 0 ? "old" : ""}">v${esc(v)} · ${cnt[v]}</span>`).join("");
    const q = $("#uq").value.trim().toLowerCase(), f = $("#uf").value;
    const list = users.filter((u, i) => (!q || (u.usuario + " " + u.email).toLowerCase().includes(q)) &&
      (!f || (f === "prem" && prem[i]) || (f === "free" && !prem[i]) || (f === "old" && uOld(u)) || (f === "blk" && u.bloqueada)));
    $("#ulist").innerHTML = list.length ? list.map((u, i) => {
      const p = uPrem(u), old = uOld(u);
      return `<div class="krow urow${u.bloqueada ? " blocked" : ""}" style="animation-delay:${Math.min(i, 12) * 25}ms">
        <div><span class="uname">${esc(u.usuario)}</span>
          ${p ? `<span class="badge b-prem">👑 Premium ${p.forever ? "para siempre" : "hasta " + fdate(p.until).split(",")[0]}</span>` : `<span class="badge b-free">Gratis</span>`}
          ${u.version_app ? `<span class="badge ${old ? "b-old" : "b-cur"}">v${esc(u.version_app)}${old ? " · desactualizada" : ""}</span>` : ""}
          ${u.bloqueada ? `<span class="badge b-blk">🚫 Bloqueada</span>` : ""}
          <div class="sub2">${esc(u.email)} · creada ${fdate(u.creada)} · última vez ${ago(u.ultimo_acceso)}${u.datos_fecha ? " · miras guardadas " + ago(u.datos_fecha) : ""}</div></div>
        <div class="acts">
          <button class="mini-btn" data-uact="prem" data-id="${u.id}">${p ? "👑 Más Premium" : "👑 Dar Premium"}</button>
          ${p ? `<button class="mini-btn" data-uact="unprem" data-id="${u.id}">Quitar Premium</button>` : ""}
          <button class="mini-btn" data-uact="pass" data-id="${u.id}" title="Si se le ha olvidado la contraseña">🔑 Nueva contraseña</button>
          <button class="mini-btn" data-uact="blk" data-id="${u.id}">${u.bloqueada ? "Desbloquear" : "Bloquear"}</button>
          <button class="mini-btn del" data-uact="del" data-id="${u.id}">Borrar</button>
        </div></div>`;
    }).join("") : `<div class="empty">${users.length ? "Nadie coincide con la búsqueda" : "Todavía no se ha registrado nadie. Las cuentas se crean desde la app 4.1 👤"}</div>`;
  }
  $("#uq").addEventListener("input", renderUsers); $("#uf").addEventListener("input", renderUsers);
  $("#ureload").addEventListener("click", async () => { await loadKeys(); loadUsers(); });
  $("#ucheck").addEventListener("click", async () => {
    if (await loadUsers(true)) toast("¡Listo! Ya se ven las cuentas 👤");
    else toast("Todavía no está. ¿Pulsaste Run y salió Success?");
  });
  $("#vform").addEventListener("submit", async e => {
    e.preventDefault();
    const f = e.target, ver = f.ultima_version.value.trim(), min = f.version_minima.value.trim();
    if (!/^\d+(\.\d+){0,3}$/.test(ver)) return toast("La última versión tiene que ser tipo 4.1");
    if (min && !/^\d+(\.\d+){0,3}$/.test(min)) return toast("La versión mínima tiene que ser tipo 4.0 (o vacía)");
    if (min && vcmp(min, ver) > 0) return toast("La mínima no puede ser mayor que la última");
    const patch = { ultima_version: ver, version_minima: min || null, descarga: f.descarga.value.trim() || null,
      novedades: f.novedades.value.split("\n").map(x => x.trim()).filter(Boolean).slice(0, 12) };
    const { error } = await db.from("app_config").update(patch).eq("id", 1);
    if (error) return toast("Error: " + error.message);
    Object.assign(cfg, patch); renderUsers(); toast("Versión guardada ✓ Las apps lo verán al abrirse");
  });
  function modal(html) {
    $("#modal").innerHTML = `<button class="close" id="m-close" aria-label="Cerrar"><svg><use href="#i-x"/></svg></button>` + html;
    $("#modal-bg").classList.add("open"); $("#m-close").onclick = close;
  }
  $("#ulist").addEventListener("click", async e => {
    const b = e.target.closest("button[data-uact]"); if (!b) return;
    const u = users.find(x => x.id === b.dataset.id); if (!u) return;
    const act = b.dataset.uact;
    if (act === "prem") {
      modal(`<span class="badge b-prem">👑 Premium</span><h2>Dar Premium a ${esc(u.usuario)}</h2>
        <p class="fine">Se crea una clave ya canjeada en su cuenta. Lo tendrá la próxima vez que abra la app.</p>
        <div class="dgrid">${[[7, "7 días"], [30, "30 días"], [90, "3 meses"], [365, "1 año"], [0, "Para siempre"]].map(([d, t]) =>
          `<button class="btn btn-sm ${d ? "btn-ghost" : "btn-primary"}" data-d="${d}">${t}</button>`).join("")}</div>`);
      $("#modal").querySelectorAll("[data-d]").forEach(x => x.onclick = async () => {
        const { data, error } = await db.rpc("admin_premium", { p_cuenta: u.id, p_dias: +x.dataset.d || null, p_quitar: false });
        if (error || !data || !data.ok) return toast("Error: " + (error ? error.message : "no eres admin"));
        close(); toast(`Premium dado a ${u.usuario} 👑`); await loadKeys(); renderUsers();
      });
      return;
    }
    if (act === "unprem") {
      if (!confirm(`¿Quitar el Premium a ${u.usuario}? Se revocan sus claves.`)) return;
      const { data, error } = await db.rpc("admin_premium", { p_cuenta: u.id, p_dias: null, p_quitar: true });
      if (error || !data || !data.ok) return toast("Error: " + (error ? error.message : "no eres admin"));
      toast("Premium quitado"); await loadKeys(); renderUsers(); return;
    }
    if (act === "pass") {
      if (!confirm(`¿Crear una contraseña nueva para ${u.usuario}? La vieja deja de valer y se le cierra la sesión en todos los PCs.`)) return;
      const { data, error } = await db.rpc("admin_nueva_pass", { p_cuenta: u.id });
      if (error || !data || !data.ok) return toast("Error: " + (error ? error.message : "no eres admin"));
      modal(`<span class="badge b-usada">🔑 Contraseña nueva</span><h2>${esc(u.usuario)}</h2>
        <p class="fine">Pásasela (por Discord, por ejemplo). Luego la puede cambiar en Ajustes → Tu cuenta.</p>
        <div class="pwbox">${esc(data.pass)}</div>
        <div class="actions"><button class="btn btn-primary" id="pw-copy">Copiar</button></div>`);
      $("#pw-copy").onclick = async () => { await navigator.clipboard.writeText(data.pass); toast("Copiada ✓"); };
      return;
    }
    let res;
    if (act === "blk") {
      if (!u.bloqueada && !confirm(`¿Bloquear a ${u.usuario}? No podrá iniciar sesión hasta que lo desbloquees.`)) return;
      res = await db.from("cuentas").update({ bloqueada: !u.bloqueada }).eq("id", u.id);
    }
    if (act === "del") {
      if (!confirm(`¿Borrar la cuenta ${u.usuario} para siempre? Se pierden sus miras guardadas y su Premium.`)) return;
      res = await db.from("cuentas").delete().eq("id", u.id);
    }
    if (res && res.error) return toast("Error: " + res.error.message);
    toast("Hecho ✓"); loadUsers();
  });

  async function load() {
    const { data, error } = await db.from("reportes").select("*").order("creado", { ascending: false }).limit(1000);
    if (error) { toast("Error: " + error.message); return; }
    if (!data.length && !rows.length) {
      const { data: adm } = await db.from("admins").select("user_id").limit(1);
      if (!adm || !adm.length) toast("Tu usuario aún no es admin en Supabase");
    }
    rows = data.sort((a, b) => (!!b.clave - !!a.clave) || (new Date(b.creado) - new Date(a.creado)));
    if (rows.some(r => r.clave) && !keys.length) loadKeys();
    render();
  }

  function render() {
    const q = $("#q").value.trim().toLowerCase(), ft = $("#f-tipo").value, fe = $("#f-estado").value;
    const open = r => !["arreglado", "descartado"].includes(r.estado);
    $("#k-total").textContent = rows.length;
    $("#k-new").textContent = rows.filter(r => r.estado === "nuevo").length;
    $("#k-bug").textContent = rows.filter(r => r.tipo === "bug" && open(r)).length;
    $("#k-sug").textContent = rows.filter(r => r.tipo === "sugerencia").length;
    $("#k-ok").textContent = rows.filter(r => r.estado === "arreglado").length;
    const list = rows.filter(r => (!ft || r.tipo === ft) && (!fe || (fe === "abiertos" ? open(r) : r.estado === fe))
      && (!q || [r.titulo, r.descripcion, r.contacto, r.nota_admin].join(" ").toLowerCase().includes(q)));
    $("#list").innerHTML = list.length ? list.map((r, i) => `
      <div class="item ${r.estado}${r.clave ? " premium" : ""}" data-id="${r.id}" style="animation-delay:${Math.min(i, 12) * 30}ms">
        <div class="ti ${r.tipo}"><svg><use href="#i-${r.tipo === "bug" ? "bug" : "bulb"}"/></svg></div>
        <div><h3>${r.clave ? `<span class="prem-star" title="Usuario Premium: soporte prioritario">⭐</span>` : ""}${esc(r.titulo)}</h3><p>${esc(r.descripcion)}</p></div>
        <div class="meta">${(r.adjuntos || []).length ? `<span class="clip"><svg><use href="#i-clip"/></svg>${r.adjuntos.length}</span>` : ""}
          <span>${new Date(r.creado).toLocaleString("es-ES", { day: "2-digit", month: "short", hour: "2-digit", minute: "2-digit" })}</span>
          <span class="badge b-${r.estado}">${ESTADOS[r.estado] || r.estado}</span></div>
      </div>`).join("") : `<div class="empty">No hay nada por aquí todavía ✨</div>`;
    document.querySelectorAll(".item").forEach(el => el.addEventListener("click", () => openRow(el.dataset.id)));
  }

  async function openRow(id) {
    const r = rows.find(x => x.id === id); if (!r) return;
    if (r.estado === "nuevo") { await update(r, { estado: "visto" }, true); }
    const m = $("#modal");
    m.innerHTML = `
      <button class="close" id="m-close" aria-label="Cerrar"><svg><use href="#i-x"/></svg></button>
      <span class="badge b-${r.estado}">${r.tipo === "bug" ? "🐞 Bug" : "💡 Sugerencia"}</span>
      <h2>${esc(r.titulo)}</h2>
      <div class="kv">
        <div><b>Enviado</b>${new Date(r.creado).toLocaleString("es-ES")}</div>
        ${r.version_app ? `<div><b>Versión app</b>${esc(r.version_app)}</div>` : ""}
        ${r.windows ? `<div><b>Windows</b>${esc(r.windows)}</div>` : ""}
        ${r.contacto ? `<div><b>Contacto</b>${esc(r.contacto)}</div>` : ""}
        ${r.clave ? `<div><b>⭐ Premium</b>${esc(r.clave)} ${(() => { const k = keys.find(x => x.clave === r.clave); return k ? "(" + K_NAMES[kState(k)] + ")" : ""; })()}</div>` : ""}
      </div>
      <div class="desc">${esc(r.descripcion)}</div>
      <div class="media" id="media">${(r.adjuntos || []).length ? "Cargando adjuntos…" : ""}</div>
      <label class="field"><span>Nota para ti</span><textarea id="m-note" rows="3" placeholder="Ej.: arreglado en la 3.8">${esc(r.nota_admin || "")}</textarea></label>
      <div class="actions">
        <select id="m-estado">${Object.entries(ESTADOS).map(([k, v]) => `<option value="${k}" ${k === r.estado ? "selected" : ""}>${v}</option>`).join("")}</select>
        <button class="btn btn-primary" id="m-save">Guardar</button>
        <button class="btn btn-danger" id="m-del">Borrar</button>
      </div>
      ${r.navegador ? `<p class="fine">${esc(r.navegador)}</p>` : ""}`;
    $("#modal-bg").classList.add("open");
    $("#m-close").onclick = close;
    $("#m-save").onclick = async () => { await update(r, { estado: $("#m-estado").value, nota_admin: $("#m-note").value.trim() || null }); toast("Guardado ✓"); close(); };
    $("#m-del").onclick = async () => {
      if (!confirm("¿Borrar este reporte y sus adjuntos para siempre?")) return;
      const paths = (r.adjuntos || []).map(a => a.path);
      if (paths.length) await db.storage.from("adjuntos").remove(paths);
      const { error } = await db.from("reportes").delete().eq("id", r.id);
      if (error) return toast("Error: " + error.message);
      rows = rows.filter(x => x.id !== r.id); render(); close(); toast("Borrado");
    };
    if ((r.adjuntos || []).length) {
      const { data, error } = await db.storage.from("adjuntos").createSignedUrls(r.adjuntos.map(a => a.path), 3600);
      const media = $("#media");
      if (error) { media.textContent = "No se han podido cargar los adjuntos"; return; }
      media.innerHTML = r.adjuntos.map((a, i) => {
        const u = data[i] && data[i].signedUrl; if (!u) return "";
        return a.tipo.startsWith("video") ? `<video src="${u}" controls preload="metadata"></video>`
          : `<a href="${u}" target="_blank" rel="noopener"><img src="${u}" alt="${esc(a.nombre)}"></a>`;
      }).join("");
    }
  }

  async function update(r, patch, silent) {
    const { error } = await db.from("reportes").update(patch).eq("id", r.id);
    if (error) { toast("Error: " + error.message); return; }
    Object.assign(r, patch); render();
    if (!silent) return;
  }

  function close() { $("#modal-bg").classList.remove("open"); }
  $("#modal-bg").addEventListener("click", e => { if (e.target.id === "modal-bg") close(); });
  addEventListener("keydown", e => { if (e.key === "Escape") close(); });

  start();
})();
