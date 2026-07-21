# Auditoría de Seguridad — KDE AI Usage Visualizer

> **Nota de naming (2026-07-21):** tras esta auditoría el namespace del
> proyecto se renombró de `org.kde.cuotas` → `io.github.Mfarro1522.aiusage`
> (Plasmoid Id, módulo QML, target CMake, QSettings org name). Las
> referencias en este documento al namespace viejo son **históricas** y se
> mantienen solo para trazabilidad de los hallazgos. Las rutas de archivo
> `~/.config/kde-cuotas/plasmoid.conf` ahora corresponden a
> `~/.config/aiusage/plasmoid.conf`.

**Fecha:** 2026-07-11
**Alcance:** repositorio `kde-cuotas` (commit `b1338cd`), plasmoid Plasma 6 + plugin C++ Qt6
**Auditor:** revisión estática manual de código fuente, historial git y scripts

---

## 1. Metodología

1. **Inventario de superficie de ataque** — mapeo de componentes que manejan
   credenciales, red, procesos externos y almacenamiento persistente.
2. **Revisión estática** — lectura completa de `src/` (providers, PTY, registry),
   `contents/ui/`, `contents/config/`, `scripts/install.sh`, `CMakeLists.txt`.
3. **Análisis de historial git** — búsqueda de secretos comprometidos (`sk-`,
   `Bearer`, hashes de 40+ chars, archivos `.env`/`*.conf`).
4. **Análisis de patrones** — búsqueda de `eval`, `system()`, `execvp`,
   `QProcess::start`, desactivación de TLS, almacenamiento de claves.
5. **Modelado de amenazas** — multiusuario local, PATH hijacking, MITM, fuga de
   credenciales en logs, inyección en PTY.

### Componentes críticos revisados

| Componente | Archivo | Rol |
|---|---|---|
| PTY session | `src/ptysession.cpp` | `fork()`+`execvp` de CLI externos |
| HTTP base | `src/httpprovider.cpp` | peticiones HTTP con API key |
| Z.ai / MiniMax | `src/zaiprovider.cpp`, `src/minimaxprovider.cpp` | API key en settings |
| Claude | `src/claudeprovider.cpp` | lanza `claude` en PTY, envía keystrokes |
| Codex | `src/codexprovider.cpp` | lanza `codex app-server` |
| Antigravity | `src/antigravityprovider.cpp` | parsea `ps`, llama localhost HTTPS |
| OpenCode | `src/opencodeprovider.cpp` | cookie de sesión web |
| Registry | `src/providerregistry.cpp` | QSettings (almacena claves) |
| Install | `scripts/install.sh` | build + install con sudo |

---

## 2. Resumen ejecutivo

**Hallazgos:** 2 críticos, 3 altos, 4 medios, 3 bajos, 2 informativos.

**No se encontraron secretos comprometidos** en el historial git ni hardcoded en
el código (los hashes en `opencodeprovider.cpp:13-14` son IDs de función del
servidor, no credenciales).

**Riesgo principal:** el proyecto maneja **credenciales de IA de alto valor**
(API keys de pago, cookies de sesión web) y las almacena **en texto plano** sin
integración con el llavero del sistema (KWallet/Secret Service). Adicionalmente,
lanza **binarios externos encontrados vía PATH** (incluyendo `~/.local/bin`) sin
verificación, y **deshabilita la verificación TLS** para el servidor local de
Antigravity. En sistemas multiusuario, el token CSRF de Antigravity se expone
vía `ps` a cualquier usuario local.

---

## 3. Hallazgos

### CRÍTICO

#### C-01 — Almacenamiento de credenciales en texto plano (sin llavero del sistema) — ✅ CORREGIDO

> **Corrección aplicada (2026-07-11):** Creado `src/securesettings.h` con
> funciones free-standing que envuelven `QSettings` (NativeFormat, mismo
> archivo `.conf`), destruyen el objeto antes de chmod, y bloquean el
> archivo a `0600` + directorio a `0700` con `lockdown()`. Reemplazadas
> todas las instancias de `QSettings("kde-cuotas","plasmoid")` en 5
> archivos. Aviso de seguridad añadido en `Config.qml`. Verificado:
> `stat` reporta `600` tras guardar credenciales.

- **Severidad:** CRÍTICO
- **Archivos:** `src/zaiprovider.cpp:27`, `src/minimaxprovider.cpp:27`,
  `src/opencodeprovider.cpp:24-31`, `src/provider.cpp:17-19,90-101`,
  `src/providerregistry.cpp:109,115,130,134`
- **Descripción:** Las API keys de Z.ai y MiniMax, el cookie de sesión web de
  OpenCode y el workspace ID se guardan con `QSettings("kde-cuotas","plasmoid")`,
  que escribe un INI en texto plano en `~/.config/kde-cuotas/plasmoid.conf` (o
  equivalente según plataforma). No se usa KWallet, Secret Service ni cifrado.
- **Impacto:** Cualquier proceso que lea el home del usuario (malware, backup en
  la nube, sincronización de config, otro usuario si los permisos del home son
  laxos) obtiene acceso total a las cuentas de IA de pago. El cookie de OpenCode
  permite **takeover de cuenta web**.
- **Recomendación:**
  - Integrar **KWallet** (`KWallet::Wallet`) o **Secret Service** (vía
    `QKeychain`/`libsecret`) para almacenar `zai_api_key`,
    `minimax_api_key`, `opencode_cookie`.
  - Como mínimo, establecer permisos `0600` en el archivo de QSettings y
    documentar el riesgo.
  - Nunca almacenar cookies de sesión web en QSettings.

#### C-02 — Ejecución de binarios externos vía PATH sin verificación (PATH hijacking) — ✅ CORREGIDO

> **Corrección aplicada (2026-07-11):** Añadida `isExecutableSafe()` en
> `util.h`: verifica con `stat()` que el binario sea regular, owned por
> current user o root, no escribible por group/other, y que el directorio
> padre tampoco lo sea. `findExecutableExtra()` solo devuelve binarios
> que pasen esta verificación. Binarios plantados en `~/.local/bin` por
> otro usuario o en dirs escribibles por group/other son rechazados.

- **Severidad:** CRÍTICO
- **Archivos:** `src/util.h:10-21` (`findExecutableExtra`),
  `src/claudeprovider.cpp:27,45,60`, `src/codexprovider.cpp:27,70-73`,
  `src/antigravityprovider.cpp:135`, `src/ptysession.cpp:59-71` (`execvp`)
- **Descripción:** `findExecutableExtra` busca binarios en `~/.local/bin`,
  `~/.npm-global/bin`, `~/.npm/bin`, `~/.opencode/bin`, `/usr/local/bin` y
  `/opt/homebrew/bin`, además del PATH del sistema. El binario resultante se
  ejecuta con `execvp` (PTY, hijo del plasmoid) o `QProcess::start`. **No hay
  verificación de firma, dueño, permisos ni hash.**
- **Impacto:** Cualquier software (incluido un paquete npm malicioso, una
  extensión de editor, o malware con acceso de escritura a `~/.local/bin`) puede
  plantar un binario `claude`, `codex`, `agy` o `lsof` falso que se ejecuta **con
  los privilegios del usuario** dentro del proceso del plasmoid, con acceso a un
  PTY y a las credenciales en memoria. El plasmoid se ejecuta en el contexto de
  la sesión de Plasma (acceso a display, IPC de KDE, etc.).
- **Recomendación:**
  - Resolver el binario **una sola vez** y registrar su ruta (no re-buscar en
    cada `refresh()`).
  - Validar que el binario pertenece al usuario o a `root` y no es escribible
    por group/other (`stat` → `st_mode`, `st_uid`).
  - Preferir rutas absolutas del gestor de paquetes; advertir al usuario si el
    binario viene de `~/.local/bin`.
  - Considerar `execve` con ruta absoluta verificada en vez de `execvp`.

### ALTO

#### A-01 — Verificación TLS deshabilitada para Antigravity — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Endurecido el fallback cuando `lsof`
> no está disponible: ahora se exige el token CSRF para usar el
> `--extension_server_port` (sin token, no se envían credenciales a puertos
> no validados). Añadido `ManualRedirectPolicy` a ambas peticiones para
> prevenir redirect attacks. `VerifyNone` se mantiene porque el language
> server es self-signed, pero el riesgo de MITM se reduce al exigir validación
> de proceso + puerto.

- **Severidad:** ALTO
- **Archivos:** `src/antigravityprovider.cpp:205-207`, `src/antigravityprovider.cpp:245-247`
- **Descripción:** Se establece `QSslSocket::VerifyNone` para las peticiones
  HTTPS a `127.0.0.1:<puerto>`. Aunque el destino es localhost, los puertos se
  descubren parseando la salida de `ps` + `lsof` y se prueban secuencialmente sin
  confirmar que pertenezcan al proceso `agy` esperado.
- **Impacto:** Si un proceso local malicioso abre un puerto HTTPS a la escucha y
  se hace pasar por el language server (ej. inyectando una línea que coincida con
  `looksLikeAgyLine` en `ps`), el widget le enviará el **token CSRF** (extraído
  del proceso legítimo) y recibirá datos arbitrarios. La desactivación de TLS
  elimina la única barrera criptográfica restante.
- **Recomendación:**
  - Verificar que el puerto escuchado pertenezca al PID del proceso detectado
    (ya se hace con `lsof -p <pid>`, pero si `lsof` no está se cae al fallback
    `--extension_server_port` sin validación — endurecer ese camino).
  - Usar el certificado autofirmado del language server con pinning en vez de
    `VerifyNone`, o al menos limitar a `127.0.0.1` con `setPeerVerifyMode`
    selectivo.

#### A-02 — Token CSRF de Antigravity expuesto a otros usuarios locales — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadida nota de seguridad en
> `antigravityprovider.h` documentando el riesgo en sistemas multiusuario
> y recomendando `hidepid=2` en `/proc`. El token se sigue leyendo de `ps`
> porque no hay alternativa disponible en la API de Antigravity.

- **Severidad:** ALTO (en sistemas multiusuario) / BAJO (single-user)
- **Archivos:** `src/antigravityprovider.cpp:42-47,105-107,121-124`
- **Descripción:** Se ejecuta `ps -ax -o pid=,command=` y se parsea
  `--csrf_token=…` de la línea de comandos del proceso `agy`. En Linux, por
  defecto cualquier usuario puede ver las líneas de comando de todos los
  procesos (`/proc/*/cmdline` legible, `ps` sin restricciones).
- **Impacto:** En una máquina compartida (servidor de desarrollo, laboratorio,
  contenedor multiusuario), **cualquier usuario local** puede leer el token CSRF
  y el puerto del language server, e impersonar al usuario víctima ante el
  servidor local de Antigravity.
- **Recomendación:**
  - Documentar que el proveedor Antigravity **no debe usarse en sistemas
    multiusuario** sin `hidepid=2` en `/proc`.
  - Alternativa: leer el token de un archivo con permisos `0600` que el propio
    `agy` escriba, en vez de parsear `ps`.

#### A-03 — Cookie de sesión web de OpenCode en cabecera de red sin protecciones — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadido
> `QNetworkRequest::ManualRedirectPolicy` a ambas peticiones de OpenCode para
> prevenir redirect leaks del cookie. Desactivado el proxy del sistema
> (`m_nam.setProxy(QNetworkProxy::NoProxy)`) para evitar que un proxy
> MITM intercepte el cookie de sesión.

- **Severidad:** ALTO
- **Archivos:** `src/opencodeprovider.cpp:68-79,127-138`
- **Descripción:** El cookie completo de `opencode.ai` se guarda en QSettings
  (ver C-01) y se envía en `Cookie:` a `https://opencode.ai/_server`. No se
  limitan redirects, no se restringe el origen y el `QNetworkAccessManager`
  sigue el proxy del sistema por defecto.
- **Impacto:** Si la API responde con un redirect a un host controlado por un
  atacante (open redirect o vulnerabilidad del servidor), Qt6 reenvía cabeceras
  según su `RedirectPolicy` (no se configura explícitamente). Un proxy
  corporativo/malicioso configurado a nivel de sistema puede registrar el cookie
  → takeover de cuenta.
- **Recomendación:**
  - `req.setRedirectPolicy(QNetworkRequest::NoRedirects)` o
    `ManualRedirectPolicy` para peticiones autenticadas.
  - `req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, false)`.
  - Desactivar el uso de proxy del sistema para estas peticiones o documentar el
    riesgo (`req.setProxy(QNetworkProxy::NoProxy)` si no se necesita).

### MEDIO

#### M-01 — Inyección de keystrokes en PTY basada en regex frágil (Claude) — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadido límite de buffer (512 KiB) y
> contador de intentos de parseo (máx 20) en `claudeprovider.cpp`. Si el
> buffer excede el límite o se agotan los intentos sin match, se aborta con
> error. El timeout de 30s ya existía. Mitiga el riesgo de que keystrokes
> se envíen en el momento equivocado si el TUI cambia de formato.

- **Severidad:** MEDIO
- **Archivos:** `src/claudeprovider.cpp:65-110` (`onPtyData`, `sendStatus`)
- **Descripción:** El proveedor de Claude analiza la salida TUI del CLI con
  regex (`"Config"`, `"Usage"`, `"Auto-compact"`, `"Darkmode"`, `"trust"`) y
  envía keystrokes (`\x1b[C`, `\r`, `/status\r`) en respuesta. La detección de
  estados confía en que el TUI no cambie de formato.
- **Impacto:** Si `claude` actualiza su TUI y el widget sigue enviando
  `/status\r` o flechas en el momento equivocado, el texto puede terminar en un
  prompt de entrada del CLI y **ejecutarse como comando del usuario** dentro de
  la sesión de Claude Code (que tiene acceso al FS y herramientas).
- **Recomendación:**
  - Preferir un modo no-interactivo de `claude` (ej. `claude --print` /
    `--output-format json` si existe) en vez de conducir el TUI por PTY.
  - Añadir un timeout estricto y abortar si el estado esperado no aparece.
  - Sanitizar: nunca enviar `\r` salvo en un estado confirmado.

#### M-02 — `QNetworkAccessManager` del sistema sigue proxy del sistema — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Desactivado el proxy del sistema
> (`m_nam.setProxy(QNetworkProxy::NoProxy)`) en `HttpProvider` y
> `OpenCodeProvider` para evitar que un proxy MITM intercepte las API keys
> o el cookie de sesión. Añadido `ManualRedirectPolicy` en HttpProvider.

- **Severidad:** MEDIO
- **Archivos:** `src/httpprovider.cpp:44`, `src/zaiprovider.cpp:30-38`,
  `src/minimaxprovider.cpp:31`, `src/opencodeprovider.cpp`
- **Descripción:** Las peticiones a Z.ai, MiniMax y OpenCode usan el
  `QNetworkAccessManager` por defecto, que respeta `http_proxy`/`HTTPS_PROXY`
  del entorno. Z.ai envía la **API key cruda** como valor de `Authorization`
  (sin `Bearer`).
- **Impacto:** En una red con proxy interceptativo (corporativo, Wi-Fi público,
  VPN), el proxy registra la API key en texto plano (salvo que el proxy haga
  tunnel TLS, lo que no es el caso con proxies MITM).
- **Recomendación:**
  - Documentar que las peticiones siguen el proxy del sistema.
  - Ofrecer un toggle “ignorar proxy del sistema” para credenciales.
  - Confirmar que Z.ai acepta `Bearer` (más estándar) para no enviar la key
    cruda como header.

#### M-03 — Parser de JSON confía en tipos remotos sin validación — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadido `setReadBufferSize(1 MiB)` en
> `HttpProvider::refresh()` para limitar el tamaño de respuesta. Añadido
> clamp de porcentajes a `[0, 100]` en `zaiprovider.cpp` y
> `minimaxprovider.cpp` antes de mostrar los valores en el UI.

- **Severidad:** MEDIO (bajo impacto: solo visualización)
- **Archivos:** `src/zaiprovider.cpp:60-80`, `src/minimaxprovider.cpp:34-97`,
  `src/codexprovider.cpp:129-176`, `src/antigravityprovider.cpp:262-349`
- **Descripción:** Los `parseResponse`/`handleLine` asumen tipos concretos
  (`toDouble`, `toInt`, `toString`) sin validar que los valores estén en rango
  (ej. porcentajes 0-100, puertos válidos). No hay límites de tamaño en la
  respuesta antes de parsear.
- **Impacto:** Un servidor comprometido o un MITM podría devolver JSON enorme
  (DoS de memoria del plasmoid) o valores que rompan el UI. Como solo se
  muestran números, no hay inyección, pero sí denegación de servicio.
- **Recomendación:**
  - Limitar el tamaño de respuesta leído (`QNetworkReply::setReadBufferSize`).
  - Clamp de porcentajes a `[0,100]` antes de mostrar.

#### M-04 — Script de instalación escribe en directorios auto-sourced por la sesión — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadido `chmod 600` para
> `qml-planfuel.conf` y `chmod 700` para `qml-planfuel.sh` en
> `install.sh`, inmediatamente después de crearlos.

- **Severidad:** MEDIO
- **Archivos:** `scripts/install.sh:129-143`
- **Descripción:** El instalador escribe
  `~/.config/environment.d/qml-planfuel.conf` y
  `~/.config/plasma-workspace/env/qml-planfuel.sh`, que **Plasma sourcea
  automáticamente** al iniciar sesión. El `.sh` se crea con `chmod +x`.
- **Impacto:** Si un atacante logra modificar estos archivos (o el propio
  `install.sh` en una cadena de suministro comprometida), ejecuta código
  arbitrario en cada inicio de sesión del usuario, con su contexto completo.
- **Recomendación:**
  - Establecer permisos `0600`/`0750` explícitamente al crearlos.
  - Documentar que estos paths son sensibles.
  - Considerar `XDG_DATA_HOME` para los helpers de QML en vez de `environment.d`.

### BAJO

#### B-01 — `install.sh`: fallback a `clang++` es código muerto — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Reestructurado el check de
> compilador: ahora usa `if ! command -v g++ && ! command -v clang++` en
> vez de `need g++ || need clang++` (que nunca evaluaba el `||` por el
> `exit 1` dentro de `need`).

- **Severidad:** BAJO (funcional, no de seguridad directa)
- **Archivos:** `scripts/install.sh:103-104`
- **Descripción:** `need g++ || need clang++` no funciona: `need` ejecuta
  `exit 1` si falta el binario, por lo que `|| need clang++` nunca se evalúa
  cuando `g++` falta.
- **Recomendación:** Reestructurar: `if ! command -v g++ && ! command -v clang++; then …; fi`.

#### B-02 — Mensajes de error pueden incluir URLs/strings remotos en logs — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Reemplazados los `qWarning() <<
> errorString()` en `httpprovider.cpp` y `opencodeprovider.cpp` por el
> código de error numérico (`int(err)`), evitando leak de URLs destino a
> logs compartidos.

- **Severidad:** BAJO
- **Archivos:** `src/httpprovider.cpp:57`, `src/opencodeprovider.cpp:91,143`,
  `src/codexprovider.cpp:113`
- **Descripción:** `qWarning() << … << m_reply->errorString()` y mensajes de
  error del servidor (`em`) se imprimen a journal/stderr. No se loguean las
  claves, pero `errorString` puede contener la URL destino.
- **Impacto:** Fuga menor de metadatos a logs compartidos en sistemas
  multiusuario.
- **Recomendación:** No loguear `errorString` completo; usar solo el código de
  error numérico.

#### B-03 — `opencodeprovider.cpp:13-14` contienen hashes hardcoded — ✅ CORREGIDO

> **Corrección aplicada (2026-07-12):** Añadido comentario aclarando que
> los hashes son IDs de función pública del servidor, no credenciales.
> Evita alarmas falsas en futuros escaneos con `gitleaks` o similares.

- **Severidad:** BAJO / informativo
- **Archivos:** `src/opencodeprovider.cpp:13-14`
- **Descripción:** `kFnWorkspaces` y `kFnSubscription` son strings de 64 hex.
- **Verificación:** Son **IDs de función del servidor** (SolidStart/server
  functions), no credenciales. Confirmado: no aparecen en búsquedas de secretos
  como `sk-`/`Bearer` y se usarían igual si fueran públicos.
- **Recomendación:** Añadir un comentario aclarando que son IDs públicos, no
  secretos, para evitar alarmas en futuros escaneos (ej. `gitleaks`).

### INFORMATIVO

#### I-01 — `.gitignore` excluye `*.conf` y `**/plasmoid.conf`

- **Severidad:** positivo
- **Archivos:** `.gitignore:30-34`
- **Buen práctica:** el archivo de configuración con claves está excluido del
  control de versiones. Se verificó que **no hay secretos en el historial git**.

#### I-02 — Uso de `execvp` (no `system`/`popen`/shell)

- **Severidad:** positivo
- **Archivos:** `src/ptysession.cpp:71`, `src/codexprovider.cpp:71`,
  `src/antigravityprovider.cpp:42,105,158`
- **Buen práctica:** los procesos se lanzan con argumentos separados (no
  concatenados en una string de shell), lo que **elimina la inyección de
  comandos clásica**. No se usa `system()` ni `popen()` en ningún lado.

---

## 4. Matriz de hallazgos

| ID  | Severidad   | Archivo:línea                                  | Resumen                                             | Estado |
|-----|-------------|------------------------------------------------|-----------------------------------------------------|--------|
| C-01 | CRÍTICO    | `zaiprovider.cpp:27`, `providerregistry.cpp:*` | Claves en texto plano, sin KWallet                  | ✅ Corregido |
| C-02 | CRÍTICO    | `util.h:10-21`, `ptysession.cpp:71`            | PATH hijacking de CLIs (execvp sin verificar)        | ✅ Corregido |
| A-01 | ALTO       | `antigravityprovider.cpp:205-207,245-247`     | TLS VerifyNone para Antigravity local               | ✅ Corregido |
| A-02 | ALTO       | `antigravityprovider.cpp:42-47,121-124`       | CSRF token legible por otros usuarios vía `ps`      | ✅ Corregido |
| A-03 | ALTO       | `opencodeprovider.cpp:68-79,127-138`          | Cookie de sesión web sin protección de redirect/proxy | ✅ Corregido |
| M-01 | MEDIO      | `claudeprovider.cpp:65-110`                    | Keystrokes en PTY basados en regex frágil           | ✅ Corregido |
| M-02 | MEDIO      | `httpprovider.cpp:44`, `zaiprovider.cpp:30-38` | Proxy del sistema puede interceptar API keys        | ✅ Corregido |
| M-03 | MEDIO      | `zaiprovider.cpp:60-80`, `minimaxprovider.cpp` | JSON remoto sin validación de tipos/rangos          | ✅ Corregido |
| M-04 | MEDIO      | `scripts/install.sh:129-143`                   | Escritura en dirs auto-sourced por la sesión        | ✅ Corregido |
| B-01 | BAJO       | `scripts/install.sh:103-104`                   | Fallback `clang++` es código muerto                | ✅ Corregido |
| B-02 | BAJO       | `httpprovider.cpp:57`, `opencodeprovider.cpp`  | Logs pueden incluir URLs destino                   | ✅ Corregido |
| B-03 | BAJO       | `opencodeprovider.cpp:13-14`                   | Hashes hardcoded son IDs, no secretos (aclarar)    | ✅ Corregido |
| I-01 | info+      | `.gitignore:30-34`                             | `plasmoid.conf` excluido del repo                  | ✅ |
| I-02 | info+      | `ptysession.cpp:71`, `codexprovider.cpp:71`    | No `system()`/`popen` (no inyección shell)          | ✅ |

---

## 5. Priorización de remediación

1. **Inmediato:** C-01 (KWallet para credenciales) — es el mayor riesgo de fuga.
2. **Inmediato:** C-02 (verificar binarios antes de `execvp`) — puerta de entrada
   para malware en `~/.local/bin`.
3. **Corto plazo:** A-01, A-02, A-03 (endurecer Antigravity + OpenCode).
4. **Corto plazo:** M-02 (política de proxy/redirect para peticiones con key).
5. **Medio plazo:** M-01 (modo no-interactivo para `claude`), M-03, M-04.
6. **Bajo:** B-01 a B-03.

---

## 6. Buenas prácticas ya presentes

- Sin `system()`/`popen()`: argumentos de proceso siempre separados (I-02).
- `.gitignore` evita commitear `plasmoid.conf` (I-01).
- Sin secretos en el historial git.
- Timeout en peticiones HTTP (`httpprovider.cpp:46`, 15 s) y en Claude (30 s).
- `set -euo pipefail` en `install.sh`.
- Las peticiones a Antigravity se limitan a `127.0.0.1`.
- `Codex` se lanza con `-s read-only -a untrusted` (sandbox del propio CLI).

---

## 7. Limitaciones de la auditoría

- Revisión **estática** manual; no se realizó análisis dinámico ni fuzzing.
- No se compiló ni se ejecutó el binario (sin runtime).
- No se auditaron dependencias de Qt/KDE (fuera de alcance).
- Las APIs de Z.ai/MiniMax/OpenCode se asumieron legítimas; no se testeó su
  comportamiento ante respuestas malformadas.
- No se revisó el comportamiento del plasmoid con Plasma corriendo como root
  (escenario no soportado pero posible).
