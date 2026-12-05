# Web de Zx_Crosshair 💎 — cómo ponerla en marcha

La web es estática (HTML + CSS + JS) y se publica gratis con **GitHub Pages**.
La base de datos de sugerencias y bugs es **Supabase**, que también es gratis.

```
index.html            página principal
admin.html            tu panel de admin (no aparece en Google)
config.js             ← lo único que tienes que editar
styles.css, app.js, admin.js
supabase_setup.sql    crea la base de datos (se pega en Supabase)
assets/               capturas, vídeo del tutorial y poster
descargas/            instalador de respaldo
vendor/supabase.js    librería de Supabase (incluida, no hace falta internet extra)
```

---

## 1. Subir la web a GitHub (5 min)

1. Entra en https://github.com/new
   - **Repository name:** `zx-crosshair`
   - Márcalo como **Public**, que Pages gratis lo necesita.
   - Pulsa **Create repository**.
2. En la página del repo, pulsa **uploading an existing file**.
   - Arrastra **todo el contenido** de esta carpeta: los archivos, no la carpeta en sí.
   - Pulsa **Commit changes**.
3. Ve a **Settings › Pages**.
   - **Source:** *Deploy from a branch*
   - **Branch:** `main` / `(root)`
   - Pulsa **Save**.
4. En 1–2 minutos la web estará en **https://rurumermar-ops.github.io/zx-crosshair/**

> Si tu usuario o el nombre del repo son otros, cambia `githubRepo` en `config.js`.

---

## 2. Publicar una versión nueva de la app

La web lee sola la **última Release** del repo. Para publicar una versión:

1. En el repo, ve a **Releases › Draft a new release**.
2. Rellena la release:
   - **Tag:** `v3.8` (o la versión que toque)
   - **Título:** `Zx_Crosshair 3.8`
   - **Descripción:** escribe las novedades, una por línea empezando por `- `. La web las enseña en la tarjeta «Novedades».
3. Arrastra el **`Zx_Crosshair_Instalador.zip`** a la zona de archivos.
4. Pulsa **Publish release**.

Al momento, la web hace esto sola:
- muestra la versión nueva, su tamaño y su fecha;
- el botón «Descargar» baja ese zip.

No tienes que tocar nada más.

> Mientras no haya ninguna Release, la web descarga el zip de la carpeta `descargas/` (la 3.8).

---

## 3. Crear la base de datos (10 min)

1. Entra en https://supabase.com y regístrate.
2. Crea un proyecto con **New project**:
   - **Nombre:** `zx-crosshair`
   - **Contraseña:** la que quieras
   - **Región:** Europe
3. Ve a **SQL Editor › New query**.
   - Pega **todo** `supabase_setup.sql` y pulsa **Run**.
   - Debe salir *Success*.
   - Puedes ejecutarlo más de una vez sin problema.
4. Ve a **Project Settings › API** (o **Data API**) y copia dos datos:
   - **Project URL** (algo como `https://abcd.supabase.co`)
   - **anon public key**: la clave larga que empieza por `eyJ…` o `sb_publishable_…`.
5. Abre `config.js` y pégalos:
   ```js
   supabaseUrl: "https://abcd.supabase.co",
   supabaseAnonKey: "eyJ...",
   ```
   La *anon key* puede ser pública: las reglas de la base de datos solo dejan **enviar** reportes, no leerlos.
   **No pegues nunca la `service_role` key.**
6. Sube el `config.js` cambiado al repo: abre el archivo en GitHub, pulsa el lápiz ✏️, pega y haz commit.

## 4. Hacerte admin

1. En Supabase, ve a **Authentication › Users › Add user › Create new user**.
   - Pon tu email y una contraseña.
   - Marca **Auto Confirm User**.
2. Copia el **User UID** de ese usuario.
3. En **SQL Editor**, ejecuta:
   ```sql
   insert into public.admins (user_id) values ('PEGA-AQUI-TU-USER-UID');
   ```
4. Recomendado: ve a **Authentication › Sign In / Providers** y desactiva **Allow new users to sign up**.
5. Entra en **https://rurumermar-ops.github.io/zx-crosshair/admin.html** con ese email y contraseña.

En el panel puedes:
- ver todos los reportes, con sus fotos y vídeos;
- filtrarlos y buscar en ellos;
- cambiar su estado (*Nuevo › Visto › En proceso › Arreglado / Descartado*);
- apuntarte notas;
- borrarlos.

---

## Límites del plan gratis de Supabase

- 500 MB de base de datos: millones de reportes de texto.
- 1 GB de archivos adjuntos. Si se llena, borra reportes viejos con vídeos desde el panel.
- Cada adjunto puede pesar como máximo **50 MB** y cada reporte llevar como máximo **6**.
- Un proyecto gratis se **pausa si pasa 7 días sin uso**. Se reactiva desde el panel de Supabase con un clic.

## Cambiar cosas rápidas

| Qué | Dónde |
|---|---|
| Enlace de Discord | `config.js › discord` |
| Repo de GitHub | `config.js › githubRepo` |
| Textos de la página | `index.html` |
| Vídeo del tutorial | `assets/video/tutorial_instalacion.mp4` y `poster.webp` |
| Capturas | `assets/img/*.webp` |

---

## 5. Claves Premium 👑

Desde la 3.8, la app pide al abrirse **Invitado** (gratis) o **Premium** (con clave).

**Activarlo (una sola vez):**
- En Supabase, ve a **SQL Editor › New query**.
- Pega **todo** `supabase_premium.sql` y pulsa **Run**.

**Crear claves:**
1. Entra en `admin.html` y abre la pestaña **🔑 Claves Premium**.
2. Elige cuántas, la duración (7, 30, 90 o 365 días, o *para siempre*) y una nota.
3. Pulsa **Generar**.
4. Copia las claves (`ZX-XXXX-XXXX-XXXX`) y pásaselas a quien quieras.

**Cómo funciona una clave:**
- Sirve para **un solo ordenador**: el primero que la mete se la queda y ya no vale para nadie más.
- Si ese mismo PC la vuelve a meter (por ejemplo, tras reinstalar), sigue funcionando.
- La duración empieza a contar cuando se canjea.

**Acciones en cada clave:**
- **Revocar:** le quita el Premium la próxima vez que abra la app con internet.
- **Liberar:** la deja libre para que se use en otro PC.
- **Borrar:** la elimina.
