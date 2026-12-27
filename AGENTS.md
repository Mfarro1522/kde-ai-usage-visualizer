# Guía para agentes (y personas) que trabajan en este repo

Un solo repositorio, **dos aplicaciones** que comparten backend y componentes de UI:

| | KDE Plasma 6 (Linux) | Windows 10/11 |
|---|---|---|
| Qué es | Un plasmoid que `plasmashell` carga en el panel | Un `.exe` propio con icono en la bandeja |
| Punto de entrada | `contents/ui/main.qml` + `src/plugin.cpp` | `windows/src/main.cpp` + `windows/qml/Main.qml` |
| Indicador | `PanelQuotaIndicator.qml` | `windows/src/trayicon.cpp` |
| Compilar | `./scripts/install.sh` | `windows\scripts\build.ps1` |

El nombre "KDE AI Usage Visualizer" es el mismo en ambos, a propósito.

## Antes de tocar nada: ¿a quién afecta este archivo?

| Ruta | Linux | Windows | Notas |
|---|:-:|:-:|---|
| `src/*.cpp`, `src/*.h` | ✅ | ✅ | Backend. Qt portable, sin APIs del sistema |
| `src/platform/platform.h` | ✅ | ✅ | Contrato: si lo cambias, implementa **los dos** lados |
| `src/platform/linux/` | ✅ | — | |
| `src/platform/windows/` | — | ✅ | |
| `src/plugin.cpp` | ✅ | — | Plugin QML para Plasma |
| `contents/ui/main.qml` | ✅ | — | Único QML que puede usar `PlasmoidItem` / `Plasmoid.*` |
| `contents/ui/**` (el resto) | ✅ | ✅ | Popup, ajustes, modelo, colores |
| `contents/config/main.xml` | ✅ | ✅ | Claves y valores por defecto de ambos |
| `contents/config/config.qml` | ✅ | — | Su lista de páginas se repite en `SettingsWindow.qml` |
| `po/` | ✅ | ✅ | Un solo catálogo |
| `resources/` | ✅ | ✅ | Logos |
| `cmake/AiusageSources.cmake` | ✅ | ✅ | **Aquí** se agregan los `.cpp` nuevos |
| `windows/` | — | ✅ | |
| `scripts/`, `package/` | ✅ | — | |
| `install.sh` | ✅ | — | Instalador rápido y actualizador de Linux |
| `install.ps1` | — | ✅ | Lo mismo para Windows; en el paquete se llama `update.ps1` |
| `.github/workflows/` | ✅ | ✅ | CI y publicación de versiones |
| `tests/` | ✅ | ✅ | Los `*_windows*.cpp` solo se compilan en Windows |

**Si trabajas en Linux**, no hace falta tocar `windows/` ni `src/platform/windows/`,
salvo por las reglas 2 y 3. **Si trabajas en Windows**, no toques `scripts/`,
`package/`, `contents/ui/main.qml` ni `src/platform/linux/`: ahí no puedes probarlos. Si no queda más
remedio, anótalo en [Pendiente de verificar](#pendiente-de-verificar).

## Reglas

1. **Nada de APIs del sistema en `src/*.cpp|h`.** Ni `<unistd.h>`, ni `<windows.h>`,
   ni `#ifdef Q_OS_*`. Va detrás de una función de `Platform` (`src/platform/platform.h`).
   Si no puedes compilar el otro sistema, escribe igualmente su implementación y dilo en
   el commit y en [Pendiente de verificar](#pendiente-de-verificar).
2. **El QML compartido solo usa lo que existe en `windows/shim/`.** Windows no tiene
   Kirigami ni Plasma: `windows/shim/org/kde/...` son sustitutos mínimos con los mismos
   nombres. Si agregas un `Kirigami.X`, un `PlasmaComponents.X` o un icono nuevo,
   agrégalo al shim o a `windows/icons/`. `test_shim` lo comprueba **también en Linux**.
3. **El popup se edita en `contents/ui/components/PopupContent.qml`**, no en `main.qml` ni
   en `windows/qml/PopupWindow.qml`. Esos dos solo lo alojan.
4. `accentFor`, `enabledIndexOf` y `resolveSelection` están en `contents/ui/main.qml` **y**
   en `windows/qml/Main.qml`. Si cambias una, cambia la otra.
5. **No "limpies" código por no usarse en tu sistema.** Comprueba la tabla: lo que en
   Linux parece muerto (el shim, `Platform::protectSecret`, `qmltypes.cpp`) lo usa Windows,
   y al revés.
6. **Credenciales solo mediante `SecureSettings`.** Nunca en la configuración de apariencia
   ni en logs. Linux: archivo `0600`. Windows: cifradas con DPAPI.
7. **No aceptes avisos de confianza ni de permisos de una CLI en nombre del usuario.**
   Muestra un mensaje que explique qué tiene que hacer.
8. Finales de línea **LF** siempre (`.gitattributes`). Un `.sh` con CRLF no arranca en Linux.

## Compilar y probar

**Linux**

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release && cmake --build build -j"$(nproc)"
ctest --test-dir build --output-on-failure
./scripts/install.sh          # para verlo en el panel
```

**Windows** (requisitos en [windows/README.md](windows/README.md))

```powershell
.\windows\scripts\build.ps1            # compila y corre los tests
.\windows\scripts\build.ps1 -Package   # además genera dist\...zip y prueba el paquete
```

| Test | Dónde | Qué protege |
|---|---|---|
| `parser_tests`, `quoparsers_tests`, `uimodel_tests` | ambos | Lógica compartida |
| `shim_tests` | ambos | Que el QML compartido no use nada que falte en Windows |
| `updatemanager_tests` | ambos | Comparación de versiones y respuestas de GitHub |
| `tests/installers/test-install-sh.sh` | ambos (Git Bash) | `install.sh` de principio a fin, con un servidor falso |
| `pty_tests`, `securesettings_tests` | ambos, con fuente distinta por sistema | La capa `Platform` y la terminal |
| `windows_app_tests` | Windows | Carga la app real y falla con cualquier aviso de QML |

## Recetas

**Agregar un proveedor**
1. `src/<nombre>provider.{h,cpp}`, heredando de `Provider` o `HttpProvider`.
2. Agregar el `.cpp` a `AIUSAGE_BACKEND_SOURCES` en `cmake/AiusageSources.cmake`.
3. Registrarlo en el constructor de `ProviderRegistry`.
4. Logos `<nombre>-dark` y `<nombre>-light` en `resources/`, y su línea en `NOTICE`.
5. Si usa credenciales, `ProviderSettingsRow.qml` y `CredentialEditor.qml`.

**Agregar una opción de apariencia**
1. Entrada con su valor por defecto en `contents/config/main.xml`.
2. `property <tipo> cfg_<clave>` y su control en `ConfigAppearance.qml`. Plasma y Windows
   enlazan las propiedades `cfg_*` por su nombre; no hay que escribir C++.
3. Si solo tiene sentido en un panel, `visible: page.panelHost`.

**Agregar texto visible**: `i18n("English text")` en QML o `tr("English text")` en C++, y la
traducción en `po/es/aiusage.po`. Las entradas `#, fuzzy` se muestran en inglés.

**Publicar una versión**
1. Sube la versión en `CMakeLists.txt` y `package/metadata.json` (tienen que coincidir), y anótala en
   `CHANGELOG.md` y en el metainfo de `package/`.
2. `git tag vX.Y.Z && git push origin vX.Y.Z`. `release.yml` compila, prueba y publica.

## Instalación y actualizaciones

```
curl … | bash / iex ──► install.sh / install.ps1 ──► GitHub Releases (paquete + SHA256SUMS)
                              ▲
botón Actualizar ── UpdateManager ── Platform::runUpdater()   (el mismo script, con --update / -Update)
```

- `src/updatemanager.cpp` es compartido: consulta la última versión una vez al día. La interfaz son
  `UpdateBanner.qml` (popup) y `UpdateRow.qml` (ajustes).
- **Nada se instala sin que el usuario pulse el botón.** No agregues instalaciones silenciosas.
- El script **reinicia a quien lo lanzó**, así que tiene que sobrevivirle: en Linux corre en una unidad
  `systemd-run` propia (si no, systemd lo mata junto con `plasmashell`) y en Windows su `QProcess`
  no se destruye nunca (`~QProcess` mata al hijo).
- **Los nombres de los archivos publicados y el formato `vX.Y.Z` son un contrato** con las versiones ya
  instaladas. Si los cambias, dejan de poder actualizarse.
- El paquete de Linux se compila en Debian 13, la distro más vieja soportada: un plugin hecho con un Qt
  más nuevo no carga en uno más viejo. `install.sh` lo comprueba con `ldd -r`.
- Los archivos en uso se reemplazan con un `rename`, nunca escribiendo encima: `plasmashell` se caería.
- Prueba los instaladores sin publicar nada: `bash tests/installers/test-install-sh.sh` (también en Git
  Bash). `AIUSAGE_RELEASES_URL` apunta los scripts y la app a `fake-releases.mjs`.

## Trampas conocidas

- **AUTOMOC y `ptysession.h`**: el header está en `src/` y su `.cpp` en `src/platform/<so>/`,
  así que CMake no lo encuentra solo. Por eso figura en `AIUSAGE_PTY_SOURCES`. Si lo quitas,
  el enlazado falla con `undefined reference to vtable`.
- **Codex**: no pases `-a/--ask-for-approval`. Los valores aceptados cambian entre versiones;
  la 0.180 rechaza `untrusted` y la CLI se cierra al instante.
- **Claude**: la fuente principal es `~/.claude.json`. La terminal (PTY) solo es el respaldo
  cuando ese dato tiene más de 10 minutos.
- **Ajustes**: en Plasma son otro proceso; en Windows, una ventana del mismo. No supongas
  ninguna de las dos cosas en código compartido.

## Pendiente de verificar

Borra cada punto cuando lo compruebes. Si dejas algo sin probar, agrégalo aquí.

**En Linux** — la separación en `src/platform/` y `PopupContent.qml` se hizo desde Windows
(2026-12-27). Se comprobó la sintaxis de los archivos de Linux y la configuración de CMake,
pero **nunca se compiló ni se ejecutó en Linux**. Antes de publicar:
- [ ] Compila y pasan todos los tests (sección anterior).
- [ ] El widget carga y el popup abre, cambia de proveedor y abre Configurar.
- [ ] Ajustes → Apariencia se ve igual que antes, incluida la sección "Avanzado".
- [ ] `~/.config/aiusage/plasmoid.conf` conserva las claves guardadas y los permisos `0600`.
- [ ] Antigravity detecta el proceso y sus puertos (`ps` / `lsof` ahora en `platform_linux.cpp`).
- [ ] `scripts/package-linux.sh` genera el paquete y `install.sh` lo instala (probado solo con comandos
      simulados).
- [ ] El botón **Actualizar** instala y `plasmashell` vuelve solo. Registro:
      `journalctl --user -u aiusage-update`.
- [ ] `scripts/install.sh` sigue escribiendo el entorno (`write_session_env` se movió a `scripts/lib/`).

**En GitHub**
- [ ] `ci.yml` y `release.yml` nunca se han ejecutado.
- [ ] El repositorio es privado: hasta que sea público y tenga una versión publicada, los comandos
      `curl` y la consulta de actualizaciones responden 404.

**En Windows**
- [ ] Antigravity con la app abierta (probado: detección de procesos y puertos; falta la cuota real).
- [ ] Z.ai, MiniMax y OpenCode con credenciales reales.
- [ ] Respaldo de Claude por ConPTY de principio a fin: arranca la CLI y lee su salida, pero en el
      equipo de prueba la CLI se cerró porque la carpeta personal no estaba marcada como de confianza.
- [ ] Windows 10 y varias pantallas con distinta escala.
