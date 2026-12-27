# KDE AI Usage Visualizer

Un widget para el panel de **KDE Plasma 6** que te muestra, en vivo, cuánta cuota te queda en tus planes de IA para programar. La idea es la misma que [codex-bar](https://github.com/...) pero pensada para Linux + KDE, con varios proveedores y un look que se integra con tu tema.

> KDE · Plasma 6 · plasmoid · IA · coding plan · cuota · rate limit · tokens · Z.ai · MiniMax · Claude · Codex · Antigravity · OpenCode · OpenAI · Anthropic · GLM

[![License: MIT](https://img.shields.io/badge/code-MIT-blue.svg)](LICENSE)
[![UI: CC-BY-SA 4.0](https://img.shields.io/badge/ui_assets-CC--BY--SA_4.0-green.svg)](NOTICE)
[![Plasma 6](https://img.shields.io/badge/Plasma-6-1d99f3.svg)](https://kde.org/plasma-desktop)

> **¿Usas Windows?** Hay una versión con icono en la bandeja del sistema y el mismo popup:
> [windows/README.md](windows/README.md). El resto de este documento es para KDE Plasma,
> salvo la instalación rápida.

---

## ¿Qué es esto?

Si usas servicios como **OpenAI Codex**, **Claude Code**, **Z.ai (GLM)**, **MiniMax**, **Antigravity** u **OpenCode**, seguramente alguna vez te topaste con que el plan se te acabó en el peor momento y no te diste cuenta. Este widget pone esa información directamente en la barra de tareas de tu escritorio, así la ves siempre de un vistazo.

No es una app aparte, no abre una ventana, no necesita que recuerdes entrar a una página. Es un pequeño icono/barra en tu panel que se actualiza solo y te dice **qué cuota está más cerca de agotarse** antes de que pase.

### ¿Qué se ve en el panel?

Una de estas formas, según el tamaño del espacio y tu preferencia:

- **Barra** con el porcentaje usado
- **Anillo/círculo** con el porcentaje adentro
- **Icono** minimalista (para cuando el panel está vertical o muy angosto)
- **Texto** mostrando el número

Y al hacer clic, se abre un popup con el detalle ordenado: primero la cuota más crítica, después tarjetas por proveedor con su estado, ventanas de tiempo y tiempo restante.

### ¿Qué proveedores entiende?

| Proveedor       | Cómo se conecta                                  |
|-----------------|--------------------------------------------------|
| **Z.ai** (GLM)  | API key directa                                  |
| **MiniMax**     | API key directa (`sk-cp-…`)                      |
| **OpenAI Codex**| Reusa la sesión de la CLI `codex` ya logueada    |
| **Claude Code** | Reusa la sesión de la CLI `claude` ya logueada   |
| **Antigravity** | Lee la sesión del language server local (`agy`)  |
| **OpenCode**    | Cookie del navegador o ID del workspace          |

Los que no configures simplemente no aparecen en el panel — no dan error ni ocupan lugar.

### ¿Y el tema?

El widget usa los **tokens semánticos de Kirigami** (los mismos que usan las apps nativas de KDE). Eso significa que:

- **Solo tema oscuro por ahora**, pero dentro de eso funciona con Breeze oscuro, temas translúcidos, opacos, de alto contraste, etc.
- Los colores de texto y fondo **los toma del tema** automáticamente, no están hardcodeados.
- El color de cada proveedor se usa solo como **señal** (puntito, icono, anillo) — nunca como color de texto, así no pelean con tu tema.
- Tendrás cero contrastes rotos si tu tema es oscuro pero con detalles de color.

---

## Instalación rápida

**Linux** (Plasma 6, sin `sudo`)

```bash
curl -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.sh | bash
```

**Windows 10/11** (PowerShell, sin permisos de administrador)

```powershell
curl.exe -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.ps1 | Out-String | iex
```

Descarga la última versión ya compilada, verifica su SHA-256 y la instala para tu usuario. En Linux,
si el paquete no es compatible con el Qt de tu distro, compila desde el código.

### Actualizar

Cuando hay una versión nueva, el popup muestra un aviso con el botón **Actualizar**. También está en
Configurar → Proveedores, al final. El botón descarga, verifica, instala y reinicia el widget (en KDE,
el panel desaparece un par de segundos). Nada se instala sin que lo pulses.

Si instalaste con `--system` o compilando, el botón dice **Ver** y abre la página de versiones.

### Desinstalar

```bash
curl -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.sh | bash -s -- --uninstall
```

En Windows, ejecuta `uninstall.ps1` desde `%LOCALAPPDATA%\Programs\KDE AI Usage Visualizer`.

## Instalación desde el código

### Lo rápido (cualquier distro con Plasma 6)

```bash
git clone https://github.com/mfarro1522/kde-ai-usage-visualizer.git
cd kde-ai-usage-visualizer
./scripts/install.sh --deps-only   # te dice qué paquetes faltan y el comando para tu distro
./scripts/install.sh --check       # verifica deps + instalación previa + entorno de sesión
./scripts/install.sh               # instala en tu usuario (~/.local)
# o: ./scripts/install.sh --system  # instalación global del sistema (no necesita env vars)
```

El script detecta solo qué paquete manager usás (pacman / dnf / zypper / apt) y te
imprime el comando exacto. Si falta alguna dependencia, no avanza y te dice qué
instalar. Si algo se rompe después, `--check` te dice qué está mal **sin tocar nada**.

Después:

1. El script ya reinicia `plasmashell` por vos (en instalaciones de usuario crea
   un drop-in de systemd con `QML_IMPORT_PATH` antes de reiniciar el servicio).
2. Click derecho en el panel → **Añadir widgets** → busca **"AI Usage"** (o **"Uso de IA"**).
3. Click derecho sobre el widget → **Configurar** → activa los proveedores que uses y pega tus claves / verifica que las CLIs estén logueadas.

> Si querés la vida más fácil, usá `./scripts/install.sh --system`. No crea archivos
> en tu `~/.config` ni necesita que la sesión sepa nada del módulo QML.

### ¿Por qué hace falta `QML_IMPORT_PATH` en una instalación de usuario?

En una instalación `--system` el módulo QML va a `/usr/lib/qt6/qml/`, que Qt ya
conoce. En una instalación de usuario va a `~/.local/lib/qt6/qml/`, y Qt **no lo
busca ahí solo**. Para que `plasmashell` lo encuentre, el instalador escribe:

| Archivo                                                         | ¿Quién lo lee?                                |
|-----------------------------------------------------------------|-----------------------------------------------|
| `~/.config/environment.d/qml-planfuel.conf`                     | `plasma-session` (cualquier sesión nueva)     |
| `~/.config/plasma-workspace/env/qml-planfuel.sh`                | `startplasma-wayland` / `startplasma-x11`     |
| `~/.config/systemd/user/plasma-plasmashell.service.d/qml-import-path.conf` | `systemd --user` (el servicio de `plasmashell`) |

Los dos primeros cubren la próxima vez que inicies sesión. El tercero es el que
hace que el `systemctl restart plasma-plasmashell.service` **realmente** propague
las variables (sin él, el servicio no hereda el entorno de `startplasma-*` y el
widget tira "module … is not installed" hasta cerrar y abrir sesión).

### Compilar a mano (opcional)

Si preferís ver cada paso:

```bash
cmake -B build -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=~/.local
cmake --build build -j"$(nproc)"
cmake --install build
```

Si instalás así en `~/.local`, tenés que correr vos el
`./scripts/install.sh --user` para que cree los archivos de entorno y reinicie
`plasmashell`, o hacerlo a mano (sección de Problemas comunes más abajo).

---

## Configurar cada proveedor

Acá va lo que necesitás tener listo para que cada proveedor aparezca en el widget.

| Proveedor       | Requisito                                                  | Dónde conseguirlo                                       |
|-----------------|------------------------------------------------------------|---------------------------------------------------------|
| **Z.ai**        | API key (token crudo)                                      | <https://z.ai/> → panel del Coding Plan                 |
| **MiniMax**     | API key con prefijo `sk-cp-…`                              | <https://platform.minimaxi.com/> → Token Plan           |
| **Codex**       | Tener la CLI `codex` instalada y haber hecho `codex login` | <https://github.com/openai/codex>                       |
| **Claude**      | Tener la CLI `claude` instalada y haber iniciado sesión    | <https://claude.ai/code>                                |
| **Antigravity** | Tener la app `agy` corriendo                               | <https://antigravity.google.com/>                       |
| **OpenCode**    | Cabecera `Cookie:` completa o un workspace ID (`wrk_…`)    | <https://opencode.ai/> → Settings → Cookies             |

**Tip:** en Codex y Claude, el widget **no guarda** tus credenciales — reusa la sesión que ya manejan esas CLIs en `~/.codex/` y `~/.claude/`. Si ya podés usar la CLI, el widget te anda sin tocar nada más.

---

## Privacidad y datos

Esto es importante: el widget habla **directo** con cada proveedor de IA. No hay servidor intermedio, no hay telemetría, no hay analytics. Lo único que sale de tu máquina son pedidos HTTPS a las APIs de los servicios que vos mismo configuraste, llevando tus propias credenciales para pedir **tu propia** cuota, y la consulta de versión nueva a GitHub.

### ¿Dónde queda cada cosa?

| Dato                                  | Dónde se guarda                                  | Quién lo lee              |
|---------------------------------------|--------------------------------------------------|---------------------------|
| API keys (Z.ai, MiniMax)              | `~/.config/aiusage/plasmoid.conf`, permisos `0600` | Solo el widget, en tu PC |
| Cookie / workspace ID de OpenCode     | Mismo archivo, mismos permisos                   | Solo el widget            |
| Auth de Codex / Claude                | La los maneja la CLI en `~/.codex/` y `~/.claude/` | La CLI, no el widget     |
| Token de Antigravity                  | Se lee del proceso `agy` con `ps`, no se persiste | Nadie, no se guarda       |

### Comportamiento de red

- **Z.ai, MiniMax, OpenCode**: HTTPS directo, **sin proxy del sistema** para los pedidos con credenciales, **no se siguen redirects**.
- **Codex, Claude**: subproceso JSON-RPC / PTY — el widget no hace pedidos de red, habla con la CLI local.
- **Antigravity**: HTTPS solo a `127.0.0.1:<puerto>` (el language server local). La verificación de TLS está relajada porque ese server usa un certificado self-signed en loopback.

- **Actualizaciones**: una consulta diaria a `github.com` para saber cuál es la última versión. No
  lleva ningún dato tuyo ni del widget, aparte de tu IP como en cualquier visita.

### Cosas a tener en cuenta

- Las credenciales se guardan en un archivo con permisos `0600` (solo vos), **todavía no en KWallet**. Si KWallet es un requisito duro para vos, esperá a la versión correspondiente del roadmap.
- **Migración desde versiones pre-0.2:** esas versiones guardaban las API keys dentro de la configuración del plasmoid en `plasma-appletsrc` (texto plano). Al actualizar, el script de instalación las elimina de ahí y deja una copia de respaldo (`plasma-appletsrc.bak-aiusage`, permisos `0600`) por si la necesitás. Las keys ahora viven solo en `~/.config/aiusage/plasmoid.conf`.
- El token CSRF de Antigravity queda visible para otros usuarios locales a través de `ps`. **No uses Antigravity en una máquina multi-usuario** a menos que el sistema tenga `hidepid=2` en `/proc`.
- Para borrar todo lo guardado:
  ```bash
  rm -f ~/.config/aiusage/plasmoid.conf
  ```

---

## Configuración (lo que se puede tocar)

Toda la configuración está en **Configurar** (click derecho sobre el widget). Hay dos pestañas.

### Pestaña **Proveedores**

- Lista scannable con ícono, nombre, método de auth, estado y switch para activar/desactivar.
- Editor de credenciales expandible, con **Guardar / Cancelar** explícitos (no se guarda al vuelo).
- Intervalo de refresh: 1 / 3 / 5 / 15 minutos.
- Botón **re-detectar** para que vuelva a buscar las CLIs y procesos.

### Pestaña **Apariencia**

Lo principal, arriba:

- **Origen del color**: color de marca del proveedor / paleta / color de destaque del sistema.
- **Forma del panel**: barra / anillo / icono.
- **Densidad**: cómoda / compacta.
- Mostrar porcentaje / mostrar icono.
- **Preview en vivo** del widget real con tus cambios.

Después hay una sección **Avanzado** (plegable) con paletas, anchos, espesores, bordes, radio de las esquinas y los layouts clásicos del popup.

---

## Problemas comunes

> Antes de tocar nada, corré `./scripts/install.sh --check`. Te dice en un
> vistazo qué dep falta, si hay una instalación previa y si `plasmashell` está
> viendo `QML_IMPORT_PATH`. No modifica nada.

**El widget no aparece después de instalar**
- El instalador ya reinicia `plasmashell` por vos. Si lo hiciste a mano y no
  anda, lo más probable es que el servicio esté corriendo sin `QML_IMPORT_PATH`.
  Confirmá con:
  ```bash
  cat /proc/$(pgrep -n plasmashell)/environ | tr '\0' '\n' | grep QML
  ```
  Si no sale nada, o faltaba el drop-in o reiniciaste `plasmashell` antes de
  tener el módulo instalado. Solución rápida:
  ```bash
  ./scripts/install-update.sh --user
  ```
  Que crea/actualiza `~/.config/systemd/user/plasma-plasmashell.service.d/qml-import-path.conf`
  y reinicia el servicio.
- Si igual no carga, verificá que esté registrado:
  `kpackagetool6 --type Plasma/Applet -l`.
- Última opción: `./scripts/uninstall.sh --all && ./scripts/install.sh --system`.
  Sin `QML_IMPORT_PATH`, sin drop-ins, sin nada que configurar.

## Actualizar una instalación hecha desde el código

`./scripts/install-update.sh` recompila e instala lo que esté en tu árbol local
(no descarga nada). Para instalar **la última versión publicada** en un paso:

```bash
./scripts/install-update.sh --user --pull
```

`--pull` hace `git pull --ff-only` antes de compilar (requiere el árbol limpio:
commiteá o stasheá tus cambios primero). El script siempre comprueba el remoto
y te avisa si hay commits nuevos disponibles — si estás sin conexión, avisa y
sigue instalando desde el árbol local.

**Un proveedor queda en "No configurado"**
- **Z.ai / MiniMax**: abrí Configuración, pegá la API key, presioná **Guardar**.
- **Codex / Claude**: verificá que la CLI esté en el `PATH` y que hayas hecho login (`codex login` / abrir `claude` una vez).
- **Antigravity**: la app `agy` tiene que estar corriendo.
- **OpenCode**: pegá la cabecera `Cookie:` completa de la sesión del navegador.

**Codex se cierra enseguida**
- Hacé `codex login` y comprobá que exista `~/.codex/auth.json`.
- Probá `codex -s read-only app-server` manualmente — si escupe JSON, el widget debería andar.

**Antigravity no muestra datos**
- Verificá que esté corriendo: `ps -ax | grep language_server`.
- Si no está, abrí la app de Antigravity.

**El cookie de OpenCode dejó de funcionar**
- Las cookies expiran. Volvé a copiarla desde opencode.ai → Settings → Cookies.
- O, para evitar la cookie, configurá manualmente el workspace ID (`wrk_…`).

**Se me filtró / rotó una credencial**
- Borrá `~/.config/aiusage/plasmoid.conf` y volvé a ingresarla.
- En OpenCode, también podés invalidar la sesión desde opencode.ai → Settings → Sessions.

---

## FAQ

**¿Funciona en Plasma 5?**
No. Necesita Plasma 6 + Qt 6.5+.

**¿Manda mis datos de uso a algún lado?**
No. No hay analytics, ni crash reporting, ni telemetría. Lo único que sale son pedidos a los proveedores de IA, llevando tus propias credenciales para pedir tu propia cuota, y una consulta diaria a GitHub para saber si hay versión nueva.

**¿Están seguras mis API keys?**
Se guardan con permisos `0600` (sólo vos podés leerlas). **No** están en KWallet todavía.

**¿Puedo agregar un proveedor que no esté?**
Por ahora no hay sistema de plugins. Si querés sumarlo, el código sigue un patrón claro (`HttpProvider` y `CliProvider`) — los PRs son bienvenidos.

**¿Por qué usa PTY / QProcess para algunos?**
Codex y Claude no exponen una API HTTP pública para consultar rate limits. Entonces el widget reusa la sesión que esas CLIs ya autenticaron localmente.

**¿Tiene algo que ver con Anthropic, OpenAI, Google, Z.ai, MiniMax u OpenCode?**
No. Los logos son marcas de sus dueños y se usan sólo para identificar al proveedor. Ver [NOTICE](NOTICE).

---

## Contribuir

Este repo contiene la versión de KDE y la de Windows. Antes de cambiar código, lee
[AGENTS.md](AGENTS.md): dice qué archivos afectan a cada una y cómo probarlas.

Issues y PRs en <https://github.com/Mfarro1522/kde-ai-usage-visualizer>.

Para el roadmap de publicación y el estado actual, mirá [docs/PLAN_PUBLICACION.md](docs/PLAN_PUBLICACION.md).

Para reportar un problema de seguridad, mirá [docs/SEGURIDAD_AUDITORIA.md](docs/SEGURIDAD_AUDITORIA.md) o abrí un advisory privado en GitHub.

---

## Licencia

- **Código fuente** (`.cpp`, `.h`, `.qml`, scripts, build): **MIT** — ver [LICENSE](LICENSE).
- **Assets de UI** (temas, gráficos originales): **CC-BY-SA 4.0**.
- **Logos de marcas** en `resources/`: son marcas registradas de sus dueños, se usan sólo para identificación. Ver [NOTICE](NOTICE).
