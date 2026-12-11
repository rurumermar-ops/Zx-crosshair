// ============================================================================
//  Zx_Crosshair · configuración de la web
//  Solo tienes que tocar este archivo. Todo lo demás funciona solo.
// ============================================================================
window.ZX_CONFIG = {
  // Repositorio de GitHub donde publicas las versiones (pestaña «Releases»).
  // La web enseña sola la última versión que subas ahí.
  githubRepo: "rurumermar-ops/zx-crosshair",

  // Si todavía no has creado ninguna «Release», se descarga este archivo de la propia web.
  descargaDeRespaldo: "descargas/Zx_Crosshair_Instalador.zip",
  versionDeRespaldo: "4.20.0",

  // Tu servidor de Discord
  discord: "https://discord.gg/GzfUbcRrQM",

  // Base de datos (Supabase). Pega aquí los dos datos de tu proyecto:
  // Supabase › Project Settings › API › «Project URL» y la clave «anon public».
  // (La clave «anon» es pública a propósito: la seguridad la ponen las reglas de supabase_setup.sql.
  //  NUNCA pongas aquí la clave «service_role».)
  supabaseUrl: "https://vyzvdkpfvkzgssrqmjsm.supabase.co",
  supabaseAnonKey: "sb_publishable_tVXn5YndOVi0M3-lmjV_5Q_6ZBGuo0C",

  // Límites de los adjuntos que puede enviar la gente
  maxAdjuntos: 6,
  maxMB: 50,
};
