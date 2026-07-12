# KDE AI Usage Visualizer — roadmap

Many providers are already in-tree. Open work is tracked as GitHub issues for PRs:

- [#1 OpenCode reliable quota](https://github.com/Mfarro1522/kde-ai-usage-visualizer/issues/1)
- [#2 Simpler one-command installer](https://github.com/Mfarro1522/kde-ai-usage-visualizer/issues/2)

---

## Historical notes: Claude / Codex / Antigravity / OpenCode

Referencias:
- [steipete/CodexBar](https://github.com/steipete/CodexBar) — macOS, 17k stars, docs por provider
- [rursache/KDECodexBar](https://github.com/rursache/KDECodexBar) — port C++/Qt6/Linux (más cercano a nosotros)

---

## Resumen de auth por provider

| Provider | Método principal (Linux) | Auth | Dificultad |
|----------|--------------------------|------|------------|
| **Claude** | CLI PTY (`claude` → `/status`) | reusa sesión del CLI | media |
| **Codex** | CLI RPC (`codex app-server` JSON-RPC) | reusa `~/.codex/auth.json` | media |
| **Antigravity** | Local LSP probe (`127.0.0.1:<port>`) | CSRF token del proceso | alta |
| **OpenCode** | HTTP a `opencode.ai/_server` + cookies o SQLite local | cookies de browser o `opencode.db` | media-alta |

> **Key insight**: Claude y Codex **no necesitan API keys** — reusan la sesión
> que el CLI ya autenticó en disco. Antigravity no necesita auth externa (lee
> el proceso local). OpenCode es el único que necesita cookies de browser.

---

## Arquitectura: qué cambiar en PlanFuel

### 1. Base class: sostrar PTY y QProcess

Hoy `HttpProvider` cubre Z.ai y MiniMax (HTTP + API key). Los nuevos providers
necesitan dos subtipos nuevos:

```
Provider (abstract)
├── HttpProvider        ← Z.ai, MiniMax (ya existen)
├── CliPtyProvider      ← Claude (PTY + parseo de texto)
├── CliRpcProvider      ← Codex (JSON-RPC sobre stdin/stdout)
└── LocalProbeProvider  ← Antigravity (ps + lsof + HTTPS localhost)
```

Archivos nuevos:

| Archivo | Rol |
|---------|-----|
| `src/cliprovider.h/cpp` | Base para CLI (QProcess/PTY) |
| `src/claudeprovider.h/cpp` | Claude vía `/status` PTY |
| `src/codexprovider.h/cpp` | Codex vía `app-server` JSON-RPC |
| `src/antigravityprovider.h/cpp` | Antigravity vía LSP local |
| `src/opencodeprovider.h/cpp` | OpenCode vía HTTP + cookies/SQLite |
| `src/ptysession.h/cpp` | Wrapper PTY (forkpty o QProcess con TTY) |

### 2. ProviderRegistry: registro dinámico

Hoy el registry crea Z.ai + MiniMax siempre. Cambiar a:

- Registrar solo providers que tengan credenciales/proceso disponible
- `Q_INVOKABLE QStringList availableProviders()` para que QML muestre solo los activos
- Config UI: un toggle por provider en vez de campos fijos

### 3. Config UI: por-provider

```
Config.qml
├── Z.ai:       [API key field]           ← ya existe
├── MiniMax:    [API key field]           ← ya existe
├── Claude:     [auto-detect: CLI found]  ← nuevo, solo toggle
├── Codex:      [auto-detect: CLI found]  ← nuevo, solo toggle
├── Antigravity: [auto-detect: running?]  ← nuevo, solo toggle
├── OpenCode:   [cookie o workspace ID]   ← nuevo
└── Refresh interval: [dropdown]          ← ya existe
```

---

## Detalle por provider

### Claude

**Método**: CLI PTY (igual que KDECodexBar)

**Cómo funciona**:
1. Buscar binario `claude` en PATH o `~/.local/bin`
2. Lanzar en PTY (pseudo-terminal para que renderice el TUI)
3. Esperar a que arranque, enviar `/status\r`
4. Navegar con flechas → hasta la tab "Usage"
5. Parsear texto sin ANSI:
   - `Current session: N% used` → Session
   - `Current week (all models): N% used` → Weekly
   - `Current week (Sonnet only): N% used` → Weekly (Sonnet)
6. Extraer reset time relativo de "(Resets in Xh Ym)"

**Auth**: ninguna — reusa la sesión que `claude` ya tiene en `~/.claude/`

**Alternativa OAuth** (más limpio, futuro):
```
GET https://api.anthropic.com/api/oauth/usage
Authorization: Bearer <token de ~/.claude/.credentials.json>
anthropic-beta: oauth-2025-04-20
```
Mapeo: `five_hour` → session, `seven_day` → weekly

**Complejidad**: media. El PTY + parseo de texto es frágil pero probado por KDECodexBar.

### Codex (OpenAI)

**Método**: CLI RPC (igual que KDECodexBar)

**Cómo funciona**:
1. Lanzar `codex -s read-only -a untrusted app-server`
2. JSON-RPC sobre stdin/stdout (línea por línea):
   - `initialize` → `{"id":1,"method":"initialize","params":{"clientInfo":{"name":"planfuel","version":"0.1"}}}`
   - `initialized` (notificación)
   - `account/rateLimits/read` → `{"id":2,"method":"account/rateLimits/read"}`
3. Parsear response:
   ```json
   { "rateLimits": {
       "primary":   { "usedPercent": 42, "resetDescription": "..." },
       "secondary": { "usedPercent": 15, "resetDescription": "..." }
   }}
   ```
4. `primary` → Session (5h), `secondary` → Weekly

**Auth**: ninguna — reusa `~/.codex/auth.json` (OAuth token del CLI)

**Alternativa OAuth directa** (futuro):
```
GET https://chatgpt.com/backend-api/wham/usage
Authorization: Bearer <token de ~/.codex/auth.json>
```

**Complejidad**: media. QProcess + JSON-RPC es más limpio que PTY.

### Antigravity

**Método**: Local LSP probe (igual que KDECodexBar)

**Cómo funciona**:
1. `ps -ax -o pid=,command=` → buscar `language_server_linux_x64` con `--app_data_dir antigravity`
2. Extraer del cmdline:
   - `--csrf_token <token>`
   - `--extension_server_port <port>`
3. `lsof -nP -iTCP -sTCP:LISTEN -a -p <pid>` → encontrar puertos listening
4. `POST https://127.0.0.1:<port>/exa.language_server_pb.LanguageServerService/GetUserStatus`
   - Headers: `X-Codeium-Csrf-Token: <token>`, `Connect-Protocol-Version: 1`
   - TLS: aceptar self-signed (loopback)
   - Body: `{"metadata":{"ideName":"antigravity","extensionName":"antigravity","ideVersion":"unknown","locale":"en"}}`
5. Parsear:
   - `userStatus.cascadeModelConfigData.clientModelConfigs[].quotaInfo.remainingFraction`
   - Mapear: Pro → "Pro", Claude → "Claude", Flash → "Flash"
   - `used = (1 - remaining) * 100`

**Auth**: ninguna — el CSRF token viene del proceso local

**Requiere**: `lsof` instalado (fallback: usar `--extension_server_port` directo)

**Complejidad**: alta. Detección de procesos + lsof + HTTPS self-signed + parsing anidado.

### OpenCode

**Método**: HTTP a `opencode.ai/_server` con cookies de browser

**Cómo funciona**:
1. Obtener cookies de `opencode.ai` (de Chrome/Firefox o manual)
2. `POST https://opencode.ai/_server` con server function IDs:
   - `workspaces` → obtener workspace ID
   - `subscription.get` → obtener usage
3. Response es `text/javascript` con objetos serializados (parsear con regex/JSON)
4. Mapear:
   - `rollingUsage.usagePercent` → Session (5h)
   - `weeklyUsage.usagePercent` → Weekly
   - Resets: `now + resetInSec`

**Alternativa local** (OpenCode Go):
- Leer `~/.local/share/opencode/opencode.db` (SQLite) para cost windows

**Auth**: cookies de browser (sessionKey) o workspace ID manual

**Complejidad**: media-alta. Extracción de cookies en Linux es compleja (Chrome encripta con DPAPI/libsecret).

**Atajo**: allow workspace ID manual en Config → skip cookie extraction.

---

## Orden recomendado de implementación

```
Fase 1: infraestructura
  └── PtySession.h/cpp (forkpty wrapper)
  └── CliProvider base class
  └── ProviderRegistry dinámico

Fase 2: Codex (más fácil — JSON-RPC limpio)
  └── codexprovider.h/cpp
  └── test: `codex --version` presente?

Fase 3: Claude (PTY + parseo)
  └── claudeprovider.h/cpp
  └── test: `claude --version` presente?

Fase 4: Antigravity (probe local)
  └── antigravityprovider.h/cpp
  └── test: proceso language_server corriendo?

Fase 5: OpenCode (HTTP + cookies)
  └── opencodeprovider.h/cpp
  └── test: workspace ID o cookies

Fase 6: polish
  └── logos de marca (resources/)
  └── Config UI con toggles por provider
  └── auto-detect: mostrar "CLI found" / "Running" / "Not installed"
```

---

## Estimación de esfuerzo

| Fase | Archivos nuevos | Líneas aprox | Dificultad |
|------|-----------------|---------------|------------|
| Infra | ptysession + cliprovider | ~200 | media |
| Codex | codexprovider | ~150 | baja-media |
| Claude | claudeprovider | ~250 | media |
| Antigravity | antigravityprovider | ~300 | alta |
| OpenCode | opencodeprovider | ~200 | media-alta |
| Polish | config + resources | ~100 | baja |

**Total**: ~1200 líneas nuevas, 5 providers nuevos.

---

## Notas técnicas

- **PTY en Linux**: usar `forkpty()` de `<pty.h>` o `QProcess` con pipes (sin TTY).
  KDECodexBar usa forkpty. Claude requiere TTY real para renderizar el TUI.
- **Codex no necesita PTY**: QProcess con stdin/stdout basta (JSON-RPC línea por línea).
- **Antigravity TLS self-signed**: `QSslConfiguration::setPeerVerifyMode(QSslSocket::VerifyNone)` solo para `127.0.0.1`.
- **OpenCode cookies**: en Linux, Chrome usa libsecret/DPAPI para encriptar cookies.
  Atajo: el usuario pega el `Cookie:` header manualmente (como CodexBar Manual mode).
- **Detección de CLI**: `QStandardPaths::findExecutable()` + paths extra (`~/.local/bin`, `~/.npm/bin`).
