# Plan de Publicación — KDE AI Usage Visualizer

Hoja de ruta para llevar el plasmoid desde su estado actual (compila y funciona
en local) hasta **publicable en KDE Store / Discover** y anunciable como beta
pública.

Última actualización: 2026-07-21

---

## Convenciones de naming (Fase 0)

| Antes | Después |
|-------|---------|
| Plasmoid Id `org.kde.cuotas` | `io.github.mfarro1522.aiusage` |
| QML module `org.kde.cuotas` | `io.github.mfarro1522.aiusage` |
| QML install path `org/kde/cuotas` | `io/github/mfarro1522/aiusage` |
| CMake target `kde_cuotas_qmlplugin` | `aiusage_qmlplugin` |
| QSettings org `kde-cuotas` | `aiusage` |
| Config file `~/.config/kde-cuotas/plasmoid.conf` | `~/.config/aiusage/plasmoid.conf` |

> **Migration note:** el proyecto aún no es público, así que no hay usuarios
> que migrar. Si en el futuro hace falta renombrar otra vez, se añadirá un
> one-shot migrator en `ProviderRegistry` que lea la viega ubicación y la
> copie a la nueva.

---

## Fase 0 — Bloqueantes legales / namespace (1 día)

Sin esto nada de lo demás tiene sentido: el namespace `org.kde.*` está
reservado para proyectos oficiales de KDE y se rechaza en revisión.

- [x] **0.1 Renombrar namespace** — Id, QML module, rutas, CMake target, QSettings
- [x] **0.2 NOTICE de marcas** — disclaimer de fair use sobre logos de marca
- [x] **0.3 Licensing dual** — code MIT, UI assets CC-BY-SA 4.0
- [x] **0.4 Verificar build limpio** tras el rename
- [x] **0.5 Lowercase del namespace** — AppStream exige rDNS en minúsculas;
  `Mfarro1522` → `mfarro1522` en todo el namespace (commit conjunto con Fase 1)

**Archivos tocados en 0.1:**
- `CMakeLists.txt`, `src/CMakeLists.txt`, `src/qmldir`
- `src/plugin.cpp`, `src/provider.cpp`, `src/securesettings.h`
- `package/metadata.json`
- `contents/ui/main.qml`, `contents/ui/config/Config.qml`
- `docs/SEGURIDAD_AUDITORIA.md` (referencias históricas al path viejo)

---

## Fase 1 — Listo para KDE Store (3-5 días)

- [x] **1.1 Metainfo AppStream** — `io.github.mfarro1522.aiusage.metainfo.xml`
  completo con `<id>`, `<name>`, `<summary>`, `<description>`, `<keywords>`,
  `<releases>`, `<content_rating>`. `appstreamcli validate` pasa (0 errores,
  solo warnings `url-not-reachable` por no tener red aquí).
- [x] **1.2 Icono propio** — SVG escalable + PNGs 32/48/64/128 en
  `resources/icons/hicolor/{scalable,32x32,...}/apps/`, instalados bajo
  `${KDE_INSTALL_ICONDIR}/hicolor`. `metadata.json` actualizado para
  referenciarlo.
- [ ] **1.3 Screenshots** — **DEFERRED**. Se generan con Plasma corriendo
  y datos reales antes del submit final a KDE Store. Los mockups SVG no
  son aceptados por los reviewers.
- [x] **1.4 CHANGELOG.md** — formato Keep a Changelog con releases 0.1.0 /
  0.2.0 / 0.3.0. Tag `v0.3.0` al final de Fase 1.
- [x] **1.5 Tests mínimos** — `tests/test_parsers.cpp` cubre Z.ai + MiniMax
  (8 casos: parsing happy path, non-TOKENS_LIMIT skip, clamp, payload
  malformado, fallback de modelo, status unlimited). `ctest` pasa 2/2
  (incluye el appstreamtest automático de KDE).
- [x] **1.6 README expandido** — badges de license/Plasma/tests, tabla
  de providers con setup, sección Privacy, Troubleshooting, FAQ, badges.
- [x] **1.7 Empaquetado GHNS** — `scripts/package-plasmoid.sh` genera
  `dist/io.github.mfarro1522.aiusage-<version>.tar.gz` válido para
  `kpackagetool6 -i` y para subir a KDE Store. Verificado: instala
  correctamente en `~/.local/share/plasma/plasmoids/`.

---

## Fase 2 — Calidad de release (1 semana)

- [x] **2.1 Limpiar código muerto** en `codexprovider.cpp` (variable `ok`
  no usada, branches redundantes) y `opencodeprovider.cpp` (branch
  inalcanzable en `refresh()`)
- [x] **2.2 Sincronizar versiones** — 0.3.0 en `CMakeLists.txt`,
  `metadata.json`, `codexprovider.cpp` clientInfo
- [x] **2.3 `QLoggingCategory`** en vez de `qDebug()` sueltos (`zaiprovider`,
  `minimaxprovider`). Categoría `ai.usage`, `QtWarningMsg` default.
- [ ] **2.4 CI** — GitHub Actions: build en Arch + Fedora + Ubuntu,
  clang-format check, SPDX check
- [ ] **2.5 SPDX headers** en cada `.cpp/.h/.qml` (`SPDX-License-Identifier`)
- [ ] **2.6 i18n completo** en QML + generar `.pot` + traducir al menos ES
- [x] **2.7 Reemplazar `Timer { interval: 1500 }` poll** por
  `QFileSystemWatcher` sobre el dir de `plasmoid.conf`, con debounce 200ms

---

## Fase 3 — Features que esperan los usuarios (2-4 semanas)

- [ ] **3.1 KWallet / Secret Service** integration real — sustituir el
  parche `chmod 0600` por almacenamiento en el llavero del sistema
- [ ] **3.2 Notificaciones de umbral** — avisar cuando un plan pasa del
  80% / 90%
- [ ] **3.3 Cache local** — ~~último dato conocido + timestamp si no hay red~~
  ✅ DONE (2026-07-21): `Provider::loadCachedSnapshot` / `saveCachedSnapshot`
  persisten a `~/.local/share/aiusage/cache/<provider>.json` (0600, TTL 7d).
  Popup card muestra "updated Xm ago".
- [ ] **3.4 Modo `claude --print`** antes de caer al PTY regex
- [ ] **3.5 Backoff exponencial** en errores de red (1s → 5s → 30s)
- [ ] **3.6 Historial / sparkline** opcional (mini-gráfico de últimas N
  lecturas)

---

## Fase 4 — Pulido (ongoing)

- [ ] **4.1 Wizard onboarding** primera ejecución
- [ ] **4.2 Multi-cuenta** por provider
- [ ] **4.3 Accesibilidad** — focus order, `accessibleName`, contraste WCAG
  AA en paletas neon/pastel
- [ ] **4.4 Drag-to-reorder** de providers en el panel
- [ ] **4.5 Click en card → abrir web del provider**
- [ ] **4.6 Acciones rápidas** (CTA "Install CLI" / "Open dashboard")

---

## Decisiones pendientes

1. **KWallet timing**: ¿en Fase 3 o mover a Fase 1? Los revisores de KDE
   Store podrían pedirlo. Recomendación: al menos documentarlo en
   `metainfo.xml` como pendiente y publicar como beta.
2. **Icono del proyecto**: ¿diseño propio (gauge / barra) o reutilizar
   uno de `preferences-system-network`? Recomendación: propio, porque es
   lo que verán en la tienda y en el panel.
3. **Licensing de logos de marca**: `Claude`, `Codex`, `OpenAI`,
   `Antigravity`, `MiniMax`, `Z.ai`, `OpenCode` son marcas registradas.
   El NOTICE debe ser claro: "no afiliados, logos usados para
   identificación del provider solamente".
4. **Channel de distribución**: ¿KDE Store únicamente, o también
   GitHub Releases + AUR + COPR? Recomendación: empezar con KDE Store +
   GitHub Releases; AUR/COPR en Fase 4.

---

## Estado actual (snapshot 2026-07-21)

- ✅ Base técnica funcional (6 providers, QML UI, theming)
- ✅ Audit de seguridad completo (13 hallazgos documentados y mitigados)
- ✅ Installer multi-distro
- ✅ README con keywords SEO
- ✅ Fase 0: namespace + NOTICE + licensing dual
- ✅ Fase 1: metainfo + icono propio + tests + packaging script + README expandido
- ⏳ Fase 2 parcial: 2.1, 2.2, 2.3, 2.7 hechos — 2.4, 2.5, 2.6 pendientes
- ⏳ Fase 3 parcial: 3.3 cache hecho — 3.1, 3.2, 3.4, 3.5, 3.6 pendientes
- ⬜ Fase 4: pendiente

---

## Pendientes priorizados (snapshot 2026-07-21)

Lista única de referencia. Orden = prioridad sugerida para retomar trabajo.

### 🔴 Bloqueantes para submit a KDE Store
1. **Screenshots reales** (item 1.3, deferred) — requiere instalar el widget
   en una sesión Plasma con datos reales y capturar 3-4 PNGs. Añadirlos al
   `<screenshots>` del metainfo.
2. **Hacer el repo público en GitHub** — las URLs del metainfo validan como
   `url-not-reachable` mientras el repo sea privado.
3. **`git push origin main --tags`** + crear GitHub Release v0.3.0 adjuntando
   `dist/io.github.mfarro1522.aiusage-0.3.0.tar.gz`.
4. **Subir el tarball a https://store.kde.org** → categoría "Plasma 6
   Plasmoids".

### 🟠 Alta prioridad (calidad / reviewers las pedirán)
5. **3.1 KWallet / Secret Service** — el parche actual `chmod 0600` sobre
   `~/.config/aiusage/plasmoid.conf` deja credenciales en texto plano. Los
   reviewers de KDE Store pueden pedir almacenamiento en el llavero.
   Documentación: `KWallet::Wallet` (KF6) o `QKeychain`/`libsecret`.
6. **2.4 CI** — GitHub Actions workflow: configure + build + ctest en
   Arch/Fedora/Ubuntu. Sin CI, cualquier contribución externa rompe cosas
   silenciosamente.
7. **2.5 SPDX headers** — KDE exige `SPDX-License-Identifier: MIT` (o
   CC-BY-SA-4.0 para assets) en cada `.cpp/.h/.qml`. Son ~20 archivos.

### 🟡 Media prioridad (UX / robustez)
8. **3.2 Notificaciones de umbral** — avisar (InhibitNotification o
   `KNotification`) cuando un plan pasa de 80% / 90%.
9. **2.6 i18n completo** — pasar strings hardcoded en QML por `i18n()`,
   generar `.pot` con `lupdate`, traducir al menos ES.
10. **3.5 Backoff exponencial** en errores de red — hoy los reintentos
    siguen el Timer del refresh normal (60s); un fallo transitorio se
    recupera tarde.
11. **3.4 Modo `claude --print --output-format json`** antes de caer al
    PTY regex (claudeprovider). Mitiga el hallazgo M-01 del audit.

### 🟢 Baja prioridad (pulido / nice-to-have)
12. **4.1 Wizard onboarding** primera ejecución.
13. **3.6 Historial / sparkline** opcional.
14. **4.2 Multi-cuenta** por provider.
15. **4.3 Accesibilidad** — focus order, `accessibleName`, contraste WCAG.
16. **4.4 Drag-to-reorder** de providers en el panel.
17. **4.5 Click en card → abrir web del provider**.
18. **4.6 Acciones rápidas** (CTA "Install CLI" / "Open dashboard").

### 📦 Empaquetado alternativo (opcional)
19. AUR package (`kde-ai-usage-visualizer-git` o similar).
20. COPR / OBS build service para Fedora/openSUSE.

---

## Cómo usar este documento

- Marcar con `[x]` los items completados
- Cada fase debe cerrarse con un commit / tag atómico
- Antes de "anunciar" (beta pública) deben estar completas Fase 0 + 1
- Antes de "recomendar como stable" deben estar completas Fase 0 + 1 + 2 +
  item 3.1 (KWallet)
- **Stand-by (2026-07-21):** Fases funcionales 2.x/3.x cerradas, lo que
  queda es publicación (1.3 screenshots + repo público) o scope más grande
  (KWallet, i18n, CI).
