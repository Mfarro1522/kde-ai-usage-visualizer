# Plan de Remediación — Auditoría de Arquitectura y Seguridad (2026-07-28)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Corregir los 6 hallazgos de seguridad y 12 de arquitectura encontrados en la auditoría del 2026-07-28, sin cambiar funcionalidad visible salvo los estilos de medidor ASCII (ARQ-07).

**Architecture:** Plasmoid Plasma 6 + plugin C++ Qt6 puro (`src/`: providers por servicio de IA sobre HTTP/CLI/PTY, registry singleton con watchdog de suspensión; `contents/ui/`: QML presentador + modelo JS puro; `scripts/`: instaladores bash). El plan refuerza primero procesos/red/credenciales (Fase 1), luego deuda DRY (Fase 2) y pulido (Fase 3).

**Tech Stack:** Qt 6.5+ / C++20, QML (QtQuick/Kirigami/Plasma), CMake + ECM, bash, QtTest.

## Restricciones globales

- Qt ≥ 6.5, C++20, Plasma 6, Linux-only para el PTY.
- **Sin dependencias nuevas de frameworks** (KWallet/QKeychain/KF6 quedan FUERA; el proyecto es deliberadamente "Pure Qt"). El almacenamiento de credenciales se endurece sin esa vía (Tarea 4). Decisión consciente, ver §2.
- No introducir inyección shell: procesos externos siempre con argumentos separados.
- Tras CADA tarea: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure` debe terminar en verde.
- Commits estilo repo: `type(scope): description` en inglés.
- No modificar la lógica de tests existentes; solo añadir.

---

## 1. Resumen de la auditoría

**Alcance:** árbol completo del repo (commit `e3736c0` + cambios sin commitear), ~8.000 líneas: `src/` (13 archivos C++), `contents/` (20 QML/JS), `scripts/` (4 bash), CMake, tests, metadatos. Re-auditoría independiente de `docs/SEGURIDAD_AUDITORIA.md` (2026-07-11).

**Verificaciones en vivo:** `~/.config/aiusage/plasmoid.conf` = `0600`, dir = `0700` ✓; 3/3 tests CTest en verde ✓; sin secretos en historial git desde la última auditoría ✓; `build/` no rastreado ✓; ningún `QSettings` directo fuera de `securesettings.h` ✓; sin `eval`/`createQmlObject` ✓.

### 1.1 Estado de los 14 hallazgos de la auditoría previa (2026-07-11)

Los **14/14 hallazgos previos siguen corregidos** en el código actual: credenciales 0600/0700 (C-01), `isExecutableSafe()` con `stat`+uid+perms (C-02), `ManualRedirectPolicy` + `NoProxy` en HTTP (A-03/M-02), exigencia de token CSRF en fallback de puerto (A-01 parcial — ver S-02), límites de buffer/parseo en Claude (M-01), clamp de % y `setReadBufferSize` (M-03), chmod en archivos de entorno (M-04), fix `need g++/clang++` (B-01), logs sin URL (B-02), comentario IDs públicos (B-03).

### 1.2 Hallazgos NUEVOS de seguridad

| ID | Severidad | Archivo | Resumen |
|----|-----------|---------|---------|
| S-01 | MEDIO | `securesettings.h:81-89`, `provider.cpp:273-280` | **Carrera de permisos:** `QSettings::sync()` escribe el archivo con el umask (0644 típico) y el `chmod 0600` llega después — ventana donde las claves son legibles por group/other. Mismo patrón en el caché JSON (`open` → `setPermissions`). |
| S-02 | MEDIO (residual aceptado) | `antigravityprovider.cpp:208,253` | `QSslSocket::VerifyNone` sigue activo para el language server (self-signed). Riesgo ya aceptado en 2026-07-12; se mantiene documentado y se reduce superficie con timeouts (Tarea 2). |
| S-03 | MEDIO | `contents/config/main.xml:7-8` | `zai_api_key`/`minimax_api_key` siguen declaradas como kcfg. Hoy nada las bindea, pero instalaciones pre-0.2 pueden conservarlas en `plasma-appletsrc` (texto plano, 0644) y un futuro `cfg_` alias las re-expondría. |
| S-04 | BAJO | `ptysession.cpp:48-72` | El hijo del `fork()` no cierra FDs heredados (`closefrom`): cualquier descriptor no-CLOEXEC de plasmashell se filtra al CLI `claude`. |
| S-05 | BAJO | `tests/test_parsers.cpp` (mains) | Los tests instancian providers reales sin `QStandardPaths::setTestModeEnabled` ni `XDG_*` aislados → leen/escriben `~/.config/aiusage` y `~/.local/share/aiusage` del desarrollador. |
| S-06 | INFO | `antigravityprovider.cpp` (csfr vía `ps`) | Token CSRF visible para otros usuarios locales — ya documentado (A-02); sin cambios. |

### 1.3 Hallazgos NUEVOS de arquitectura

| ID | Severidad | Archivo | Resumen |
|----|-----------|---------|---------|
| ARQ-01 | ALTO | `antigravityprovider.cpp:40-59` | `ps.waitForFinished(2000)` **bloquea el hilo GUI**: se llama al construir el provider (arranque del plasmoid), al abrir el popup (`recheckAll`, `main.qml:151`) y en cada refresh. Hasta 2 s de panel congelado por llamada. |
| ARQ-02 | ALTO | `ptysession.cpp:48-72` | **`fork()` en proceso multihilo con reservas de memoria Qt en el hijo** (`toLocal8Bit`, `QList`, `std::vector` antes del `exec`): si otro hilo de plasmashell retiene el lock de malloc, el hijo puede interbloquearse. Además `close()` con SIGTERM+WNOHANG puede dejar zombies (sin escalado a SIGKILL). |
| ARQ-03 | MEDIO | `antigravityprovider.cpp`, `opencodeprovider.cpp` | Sin timeout propio: si el peer acepta y no responde, el provider cuelga hasta el watchdog de 60 s. `HttpProvider` sí tiene 15 s. |
| ARQ-04 | MEDIO | varios | DRY: paletas duplicadas (`colorThemes.js` vs inline en `ConfigAppearance.qml:43-79`); `formatReset` duplicada en `zaiprovider.cpp:49-58` y `minimaxprovider.cpp:59-68` pese a `util.h:59`; bloque de ~90 líneas de restart de plasmashell duplicado entre `install.sh:177-255` e `install-update.sh:99-153` (ya divergen); construcción de slug repetida 4×. |
| ARQ-05 | MEDIO | `po/`, `CMakeLists.txt:21`, `Messages.sh`, `src/*.cpp` | i18n rota: `po/es/aiusage.po` existe pero CMake incluye `ECMPoQmTools` sin usarlo → nunca se compila/instala el catálogo; `Messages.sh` extrae solo 2 de 13 archivos C++; ningún string C++ usa `tr()` (todos los `statusMessage` salen en inglés). |
| ARQ-06 | BAJO | `CMakeLists.txt`, `scripts/*`, `src/codexprovider.cpp:112-113`, `package/*.metainfo.xml`, `src/plugin.cpp:12` | Deriva de naming/versión del rename: `planfuel_resolve_qmldir`, `PLANFUEL_QML_INSTALL_DIR`, archivos `qml-planfuel.{conf,sh}` escritos en `$HOME`, `CuotasQmlPlugin`, clientInfo Codex `"planfuel" v0.3.0` (proyecto en 0.4.0), releases de AppStream se quedan en 0.3.0. |
| ARQ-07 | MEDIO | `ConfigAppearance.qml:159-168` vs `PanelQuotaIndicator.qml:230-245` | Config ofrece estilos `hash`/`dots`/`braille` pero el render ASCII siempre dibuja `█░` (blocks): opciones muertas que mienten al usuario. |
| ARQ-08 | MEDIO | `tests/` | Cobertura hueca: 0 tests para parsers de Codex (JSON-RPC), Antigravity (quota/lsof) y OpenCode (regex), ni para permisos de `SecureSettings`. |
| ARQ-09 | BAJO | `provider.cpp:52-105` | `brandIconPathForTheme()` hace hasta ~96 `QFile::exists` por llamada y QML la invoca por repintado; sin caché. |
| ARQ-10 | — | — | (fusionado con S-03) |
| ARQ-11 | BAJO | `securesettings.h` | Un `QSettings` por llamada: cada `refreshAll()` construye ~18 instancias + `lockdown()` redundante (chmod por `sync()`). Correcto pero ruidoso; se mitiga gratis en Tarea 4. |
| ARQ-12 | BAJO | varios | Código muerto: `m_exitNotifier` nunca usado (`ptysession.h:31`), `if` con cuerpo vacío (`providerregistry.cpp:296-298`), `Content-Type` en petición GET (`httpprovider.cpp:41`), piso de intervalo 15 s (`main.qml:137`) vs 60 s mínimo del combo de config. |

### 1.4 Decisiones conscientes (no son tareas)

- **KWallet/QKeychain:** la recomendación original de C-01 se sustituyó por 0600/0700. Mantener `Pure Qt` evita la dependencia KF6; el modelo de amenaza es escritorio monousuario. La Tarea 4 elimina la carrera residual. Reabrir solo si el proyecto acepta deps KF6.
- **`VerifyNone` (S-02):** aceptado; el provider exige CSRF token + `lsof -p <pid>` y solo habla con `127.0.0.1`, lo que ya reduce el MITM a procesos del propio usuario.

---

## 2. Tareas

> Orden sugerido: estrictamente secuencial por número. T6 refactoriza `codexprovider.cpp`; T13 también lo toca — hacer T6 primero evita conflictos.

### Tarea 0: Snapshot del árbol de trabajo

**Files:**
- Modify: (ninguno — control de versiones)

Hay cambios sin commitear (`README.md`, `scripts/install.sh`, `scripts/install-update.sh`, borrado de `.zcode/...`, `opencode.json` sin rastrear). El plan necesita un punto de retorno limpio.

- [x] **Paso 1: Commitear o stashear el trabajo pendiente (pedir confirmación al usuario antes de cualquier mutación git)**

```bash
git add README.md scripts/install.sh scripts/install-update.sh
git commit -m "docs+scripts: clarify user-install env plumbing and restart flow"
git status --short   # solo opencode.json y .zcode deben quedar pendientes
```

---

### Tarea 1: fork-safety del PtySession (ARQ-02 + S-04)

**Files:**
- Modify: `src/ptysession.cpp` (start: construir argv antes del fork; hijo sin reservas Qt; closefrom; SIGKILL)
- Modify: `src/ptysession.h` (getter de pid para tests; borrar `m_exitNotifier` muerto)
- Test: `tests/test_pty.cpp` (nuevo)
- Modify: `tests/CMakeLists.txt` (registrar test_pty)

**Interfaces:**
- Produces: `int PtySession::childPid() const` — nuevo getter público usado por el test; comportamiento externo de `start()/write()/close()` sin cambios.

- [x] **Paso 1: Test que falla — eco PTY y reaping sin zombie**

`tests/test_pty.cpp`:
```cpp
// PTY roundtrip: spawn /bin/cat through PtySession, echo data back, then
// close() must reap the child (no zombie) even if it ignores SIGTERM timing.
#include <QtTest/QtTest>
#include <signal.h>
#include <errno.h>
#include "ptysession.h"

class TestPty : public QObject {
    Q_OBJECT
private slots:
    void echoRoundtripAndReaping();
};

void TestPty::echoRoundtripAndReaping() {
    PtySession session;
    QVERIFY(session.start(QStringLiteral("/bin/cat"), {}));
    QVERIFY(session.isRunning());
    const int pid = session.childPid();
    QVERIFY(pid > 0);

    QSignalSpy spy(&session, &PtySession::dataRead);
    session.write("aiusage-pty-test\n");
    QVERIFY(spy.wait(3000));
    QVERIFY(spy.first().first().toByteArray().contains("aiusage-pty-test"));

    session.close();
    QVERIFY(!session.isRunning());
    // After close() the child must be fully reaped: kill() must report ESRCH.
    QTest::qWait(100);
    QCOMPARE(::kill(pid, 0), -1);
    QCOMPARE(errno, ESRCH);
}

QTEST_GUILESS_MAIN(TestPty)
#include "test_pty.moc"
```

Añadir a `tests/CMakeLists.txt`:
```cmake
add_executable(test_pty test_pty.cpp ${CMAKE_SOURCE_DIR}/src/ptysession.cpp)
target_link_libraries(test_pty PRIVATE Qt6::Core Qt6::Test)
target_include_directories(test_pty PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME pty_tests COMMAND test_pty)
# openpty/login_tty
if(UNIX AND NOT APPLE)
    find_library(UTIL_LIB util)
    if(UTIL_LIB)
        target_link_libraries(test_pty PRIVATE ${UTIL_LIB})
    endif()
endif()
```

- [x] **Paso 2: Compilar y comprobar que falla (no existe `childPid`)**

Run: `cmake -B build >/dev/null && cmake --build build --target test_pty -j4`
Expected: FAIL de compilación — `no member named 'childPid'`.

- [x] **Paso 3: Implementar**

En `src/ptysession.h`: añadir `int childPid() const { return m_childPid; }` en la sección pública y **eliminar** `class QSocketNotifier *m_exitNotifier = nullptr;`.

En `src/ptysession.cpp`, reemplazar el cuerpo del hijo y mover la construcción de argv ANTES del `fork()`:

```cpp
    // Build the argv vector in the PARENT. After fork() the child of a
    // multithreaded process (plasmashell runs the QML scene graph on its own
    // thread) may only call async-signal-safe functions until exec(): Qt
    // containers allocate and can deadlock on another thread's malloc lock.
    QByteArray prog = program.toLocal8Bit();
    QList<QByteArray> argBytes;
    argBytes.reserve(args.size());
    for (const QString &a : args)
        argBytes.append(a.toLocal8Bit());
    std::vector<char *> argv;
    argv.push_back(prog.data());
    for (auto &b : argBytes)
        argv.push_back(b.data());
    argv.push_back(nullptr);

    pid_t pid = fork();
```

En el branch `pid == 0` del hijo, después de `login_tty(...)` y **antes** de `execvp`:
```cpp
        // Close inherited descriptors: plasmashell's sockets/FDs must not leak
        // into the CLI. (stdin/stdout/stderr were just re-pointed at the PTY.)
        for (int fd = 3; fd < 256; ++fd)
            ::close(fd);
        execvp(prog.constData(), argv.data());
        _exit(127);
```

En `close()`, escalar a SIGKILL para garantizar el reaping:
```cpp
    if (m_childPid > 0) {
        kill(m_childPid, SIGTERM);
        int status = 0;
        bool reaped = false;
        for (int i = 0; i < 20 && !reaped; ++i) { // ~200 ms grace
            reaped = (waitpid(m_childPid, &status, WNOHANG) == m_childPid);
            if (!reaped)
                usleep(10000);
        }
        if (!reaped) { // SIGTERM ignorado → SIGKILL y reap bloqueante
            kill(m_childPid, SIGKILL);
            waitpid(m_childPid, &status, 0);
        }
        m_childPid = -1;
    }
```

- [x] **Paso 4: Tests en verde**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: 4/4 PASS (appstreamtest, parser_tests, uimodel_tests, pty_tests).

- [x] **Paso 5: Commit**

```bash
git add src/ptysession.cpp src/ptysession.h tests/test_pty.cpp tests/CMakeLists.txt
git commit -m "fix(pty): fork-safety — pre-built argv, close inherited fds, kill escalation"
```

---

### Tarea 2: Timeouts de red en Antigravity y OpenCode (ARQ-03)

**Files:**
- Modify: `src/antigravityprovider.h` (miembro `QTimer m_timeout`)
- Modify: `src/antigravityprovider.cpp` (start/stop/abort del timeout)
- Modify: `src/opencodeprovider.h` (miembro `QTimer m_timeout`)
- Modify: `src/opencodeprovider.cpp` (idem)

**Interfaces:**
- Produces: ninguna nueva; comportamiento observable = `fail("… timed out")` a los 15 s en vez de colgar 60 s.

- [x] **Paso 1: Implementar en Antigravity**

`antigravityprovider.h`: añadir `#include <QTimer>` y en privado `QTimer m_timeout;`.

`antigravityprovider.cpp`, en el constructor tras `recheckAvailability()`:
```cpp
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        qCWarning(aiUsage) << "AntigravityProvider: request timed out";
        if (m_activeReply) {
            m_activeReply->disconnect(this); // corta la cadena de puertos
            m_activeReply->abort();
            m_activeReply->deleteLater();
            m_activeReply = nullptr;
        }
        fail(QStringLiteral("Antigravity probe timed out"));
    });
```
En `refresh()` tras `setState(ProviderState::Loading)`: `m_timeout.start(15000);`
En los dos puntos donde el dato llega bien (`applyQuotaSummary()` retorna true, l.229-230, y `applyUserStatus()` true, l.263-265): `m_timeout.stop();` antes de `m_fetching = false;`
En `fail()`: `m_timeout.stop();` al inicio.
En `forceAbort()`: `m_timeout.stop();` tras `Provider::forceAbort()`.

- [x] **Paso 2: Implementar en OpenCode**

`opencodeprovider.h`: añadir `#include <QTimer>` y `QTimer m_timeout;` en privado.

`opencodeprovider.cpp`, en el constructor:
```cpp
    m_timeout.setSingleShot(true);
    connect(&m_timeout, &QTimer::timeout, this, [this]() {
        if (m_activeReply) {
            m_activeReply->disconnect(this);
            m_activeReply->abort();
            m_activeReply->deleteLater();
            m_activeReply = nullptr;
        }
        fail(QStringLiteral("OpenCode request timed out"));
    });
```
En `refresh()`, tras `setState(ProviderState::Loading)`: `m_timeout.start(15000);`
En el callback de `fetchSubscription` donde `m_fetching = false;` (l.147): `m_timeout.stop();` justo antes.
En `fail()`: `m_timeout.stop();` al inicio. En `forceAbort()`: `m_timeout.stop();` tras `Provider::forceAbort()`.

- [x] **Paso 3: Build + tests**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: PASS (sin tests nuevos — verificación manual posterior: popup abre y no cuelga >15 s con `agy` apagado).

- [x] **Paso 4: Commit**

```bash
git add src/antigravityprovider.* src/opencodeprovider.*
git commit -m "fix(net): add 15s timeouts to Antigravity and OpenCode probes"
```

---

### Tarea 3: `recheckAvailability()` de Antigravity asíncrono (ARQ-01)

**Files:**
- Modify: `src/antigravityprovider.h` (miembro `QProcess *m_availProbe`)
- Modify: `src/antigravityprovider.cpp` (`recheckAvailability()` basado en señales)

**Interfaces:**
- Consumes: `looksLikeAgyLine()` (static existente en el .cpp).
- Produces: misma firma; deja de bloquear — el estado se actualiza en el callback.

- [x] **Paso 1: Implementar**

`antigravityprovider.h`: `#include <QProcess>` ya llega vía el .cpp; añadir forward `class QProcess;` en el header (ya incluye QNetwork… añadirlo) y miembro privado `QProcess *m_availProbe = nullptr;`.

`antigravityprovider.cpp`, reemplazar `recheckAvailability()` completo:
```cpp
void AntigravityProvider::recheckAvailability() {
    // Async: never block the GUI thread with waitForFinished(). This runs at
    // plasmoid load (provider ctor), on popup open (recheckAll) and per-refresh.
    if (m_availProbe)
        return;
    m_availProbe = new QProcess(this);
    connect(m_availProbe, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this](int, QProcess::ExitStatus) {
        QProcess *ps = m_availProbe;
        m_availProbe = nullptr;
        const QString out = QString::fromUtf8(ps->readAllStandardOutput());
        ps->deleteLater();
        bool found = false;
        const QStringList lines = out.split(QLatin1Char('\n'));
        for (const QString &line : lines) {
            if (looksLikeAgyLine(line)) {
                found = true;
                break;
            }
        }
        setAvailable(found);
        if (!found) {
            setState(ProviderState::Unavailable);
            setStatusMessage(QStringLiteral("Start Antigravity app or `agy` CLI"));
        } else if (state() == ProviderState::Unavailable) {
            setStatusMessage(QStringLiteral("`agy` detected — refresh to load quota"));
        }
    });
    m_availProbe->start(QStringLiteral("ps"),
                        {QStringLiteral("-ax"), QStringLiteral("-o"), QStringLiteral("pid=,command=")});
}
```

- [x] **Paso 2: Verificar que no queda ningún waitForFinished en providers**

Run: `grep -rn "waitForFinished" src/`
Expected: solo `codexprovider.cpp:30` (destructor, acotado a 1 s — aceptable) — **cero** en `antigravityprovider.cpp`.

- [x] **Paso 3: Build + tests + verificación manual**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure && ./scripts/install-update.sh --user`
Expected: tests PASS; al abrir el popup no hay congelamiento perceptible.

- [x] **Paso 4: Commit**

```bash
git add src/antigravityprovider.h src/antigravityprovider.cpp
git commit -m "fix(antigravity): non-blocking availability probe (no GUI-thread wait)"
```

---

### Tarea 4: Permisos de credenciales sin carrera (S-01 + ARQ-11)

**Files:**
- Modify: `src/securesettings.h` (`ensureLockedFile()` previo a escritura)
- Modify: `src/provider.cpp` (`saveCachedSnapshot` con permisos previos)
- Test: `tests/test_securesettings.cpp` (nuevo)
- Modify: `tests/CMakeLists.txt` (registrar test)

**Interfaces:**
- Produces: `SecureSettings::ensureLockedFile(const QString &path)` — crea (si hace falta) y fija `0600`/dir `0700` ANTES de cualquier escritura; idempotente.

- [x] **Paso 1: Test que falla**

`tests/test_securesettings.cpp`:
```cpp
// SecureSettings must leave the credential file at 0600 / dir 0700 with no
// 0644 window that another local user could read during the write.
#include <QtTest/QtTest>
#include <QTemporaryDir>
#include <sys/stat.h>
#include "securesettings.h"

class TestSecureSettings : public QObject {
    Q_OBJECT
private slots:
    void credentialsAre0600Dir0700();
};

void TestSecureSettings::credentialsAre0600Dir0700() {
    // XDG_CONFIG_HOME was redirected in main() BEFORE QCoreApplication existed
    // (QStandardPaths/QSettings cache locations at first use).
    SecureSettings::setValue(QStringLiteral("test_api_key"), QStringLiteral("sekret"));

    const QString p = SecureSettings::path();
    QVERIFY(p.startsWith(tmp.path()));
    struct stat st {};
    QCOMPARE(::stat(p.toLocal8Bit().constData(), &st), 0);
    QCOMPARE(st.st_mode & 0777, 0600);
    struct stat dst {};
    QCOMPARE(::stat(QFileInfo(p).absolutePath().toLocal8Bit().constData(), &dst), 0);
    QCOMPARE(dst.st_mode & 0777, 0700);
}

int main(int argc, char **argv) {
    // Must be set before QCoreApplication construction touches QStandardPaths.
    QTemporaryDir tmp;
    qputenv("XDG_CONFIG_HOME", QFile::encodeName(tmp.path()));
    TestSecureSettings tc;
    return QTest::qExec(&tc, argc, argv);
}
#include "test_securesettings.moc"
```

Registrar en `tests/CMakeLists.txt`:
```cmake
add_executable(test_securesettings test_securesettings.cpp)
target_link_libraries(test_securesettings PRIVATE Qt6::Core Qt6::Test)
target_include_directories(test_securesettings PRIVATE ${CMAKE_SOURCE_DIR}/src)
add_test(NAME securesettings_tests COMMAND test_securesettings)
```

- [x] **Paso 2: Ejecutar — debe pasar ya con 0600 (el lockdown posterior existe) pero dejar constancia del objetivo real al añadir assert de pre-condición**

Run: `cmake -B build && cmake --build build --target test_securesettings -j4 && ./build/tests/test_securesettings`
Expected: PASS. (El test blinda la regresión; el cambio de orden cierra la ventana temporal que el test no puede medir.)

- [x] **Paso 3: Implementar `ensureLockedFile` y usarlo ANTES de escribir**

En `src/securesettings.h`, tras `lockdown()`:
```cpp
/// Create (if needed) and lock the file to 0600 + dir to 0700 BEFORE any
/// write. QSettings rewrites the file via rename: pre-setting the mode means
/// the replaced file keeps 0600 the whole time — no 0644 umask window.
inline void ensureLockedFile() {
    const QString p = path();
    if (p.isEmpty()) return;
    const QString dirPath = QFileInfo(p).absolutePath();
    QDir().mkpath(dirPath);
    const QByteArray dirBytes = QFile::encodeName(dirPath);
    ::chmod(dirBytes.constData(), 0700);
    const QByteArray fileBytes = QFile::encodeName(p);
    int fd = ::open(fileBytes.constData(), O_CREAT | O_WRONLY, 0600);
    if (fd >= 0) {
        ::fchmod(fd, 0600);
        ::close(fd);
    }
}
```
(`#include <fcntl.h>` arriba.) En `setValue` (ambas sobrecargas), llamar `ensureLockedFile();` **antes** de abrir el scope de `QSettings`, y eliminar el `lockdown()` de `sync()` (lectura no debe hacer chmod — ARQ-11; el archivo ya nace 0600).

En `src/provider.cpp` `saveCachedSnapshot()`, fijar permisos antes de escribir: insertar antes del `f.open(...)`:
```cpp
    // Lock perms before any content hits disk (same race as SecureSettings).
    const QString p = cachePath();
    int fd = ::open(QFile::encodeName(p).constData(), O_CREAT | O_WRONLY, 0600);
    if (fd >= 0) { ::fchmod(fd, 0600); ::close(fd); }
```
(`#include <fcntl.h>` + `#include <sys/stat.h>` en provider.cpp) y borrar el `f.setPermissions(...)` posterior al `open`.

- [x] **Paso 4: Build + tests + verificación en vivo**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure && ./scripts/install-update.sh --user && stat -c '%a %n' ~/.config/aiusage/plasmoid.conf`
Expected: 5/5 PASS; `600 ~/.config/aiusage/plasmoid.conf`.

- [x] **Paso 5: Commit**

```bash
git add src/securesettings.h src/provider.cpp tests/test_securesettings.cpp tests/CMakeLists.txt
git commit -m "fix(credentials): pre-lock 0600 before writes — close umask race window"
```

---

### Tarea 5: Eliminar kcfg de claves + purga de residuos (S-03)

**Files:**
- Modify: `contents/config/main.xml` (quitar entradas `zai_api_key`/`minimax_api_key`)
- Modify: `scripts/install-update.sh` (purga de residuos en appletsrc con backup)
- Modify: `README.md` (nota de migración)

- [x] **Paso 1: Quitar las entradas vestigiales de `contents/config/main.xml` (líneas 7-8)**

```xml
<!-- borrar:
        <entry name="zai_api_key" type="String"><default></default></entry>
        <entry name="minimax_api_key" type="String"><default></default></entry>
-->
```

- [x] **Paso 2: Añadir purga de residuos en `scripts/install-update.sh`, justo antes de `echo "==> Install ($MODE)"`**

```bash
# One-time migration: pre-0.2 releases stored API keys in plasmoid kcfg
# (plasma-appletsrc, mode 0644). Strip them, keeping a one-off backup.
APPLET_SRC="$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
if [[ -f "$APPLET_SRC" ]] && grep -qE '^(zai_api_key|minimax_api_key)=' "$APPLET_SRC"; then
  echo "==> Stripping legacy plaintext API keys from appletsrc (backup kept)"
  [[ -f "$APPLET_SRC.bak-aiusage" ]] || cp "$APPLET_SRC" "$APPLET_SRC.bak-aiusage"
  chmod 600 "$APPLET_SRC.bak-aiusage"
  sed -i -E '/^(zai_api_key|minimax_api_key)=/d' "$APPLET_SRC"
fi
```

- [x] **Paso 3: Verificar**

Run: `grep -n "api_key" contents/config/main.xml; bash -n scripts/install-update.sh && ./scripts/install-update.sh --user`
Expected: sin coincidencias en main.xml; sintaxis OK; si había residuos, quedan eliminados (y backup `0600`).

- [x] **Paso 4: Commit**

```bash
git add contents/config/main.xml scripts/install-update.sh README.md
git commit -m "fix(config): drop vestigial kcfg API-key entries + purge legacy residues"
```

---

### Tarea 6: Extraer parsers Codex/Antigravity/OpenCode testables + tests (ARQ-08)

**Files:**
- Create: `src/quoparsers.h`, `src/quoparsers.cpp`
- Modify: `src/codexprovider.cpp` (delegar en el parser libre; conserva JSON-RPC)
- Modify: `src/antigravityprovider.cpp` (`applyQuotaSummary`/`applyUserStatus` delegan)
- Modify: `src/opencodeprovider.cpp` (el bloque `grab`/regex delega)
- Modify: `src/CMakeLists.txt` (añadir quoparsers.cpp)
- Test: `tests/test_quoparsers.cpp` (nuevo); Modify: `tests/CMakeLists.txt`

**Interfaces:**
- Consumes: `UsageSnapshot`/`UsageLimit` (provider.h), `formatResetFromSecs/Iso` (util.h).
- Produces (firmas exactas, namespace `QuoParsers`):
```cpp
UsageSnapshot parseCodexRateLimits(const QJsonObject &result);
UsageSnapshot parseAgyQuotaSummary(const QJsonObject &root);   // {} → límites vacíos
UsageSnapshot parseAgyUserStatus(const QJsonObject &root);     // incluye curado Claude/Pro/Flash
UsageSnapshot parseOpenCodeSubscription(const QString &text);  // regex+JSON
```
Los providers adaptan: vacío ⇒ `fail(...)` (misma conducta actual).

- [x] **Paso 1: Test que falla** — `tests/test_quoparsers.cpp` (estilo `test_parsers.cpp`, funciones libres: sin harness). Casos mínimos:
```cpp
#include <QtTest/QtTest>
#include <QJsonDocument>
#include <QJsonObject>
#include "quoparsers.h"

class TestQuoParsers : public QObject {
    Q_OBJECT
private slots:
    void codexPrimarySecondary();
    void codexEmptyResult();
    void agyQuotaSummaryBuckets();
    void agyUserStatusCurated();
    void opencodeRegexAndJson();
};

void TestQuoParsers::codexPrimarySecondary() {
    const auto result = QJsonDocument::fromJson(R"({"rateLimits":{
        "primary":{"windowDurationMins":300,"usedPercent":42.0},
        "secondary":{"windowDurationMins":10080,"usedPercent":80.5}}})").object();
    const auto snap = QuoParsers::parseCodexRateLimits(result);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Session"));
    QCOMPARE(snap.limits[0].used, 42.0);
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));
}

void TestQuoParsers::codexEmptyResult() {
    QCOMPARE(QuoParsers::parseCodexRateLimits(QJsonObject{}).limits.size(), 0);
}

void TestQuoParsers::agyQuotaSummaryBuckets() {
    const auto root = QJsonDocument::fromJson(R"({"response":{"groups":[
        {"displayName":"Gemini models","buckets":[
          {"displayName":"5h","remainingFraction":0.25,
           "resetTime":"2999-01-01T00:00:00Z"}]}]}})").object();
    const auto snap = QuoParsers::parseAgyQuotaSummary(root);
    QCOMPARE(snap.limits.size(), 1);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Gemini · 5h"));
    QCOMPARE(snap.limits[0].used, 75.0);
}

void TestQuoParsers::agyUserStatusCurated() {
    const auto root = QJsonDocument::fromJson(R"({"userStatus":
        {"cascadeModelConfigData":{"clientModelConfigs":[
          {"label":"Claude Sonnet","quotaInfo":{"remainingFraction":0.4}},
          {"label":"Gemini Pro","quotaInfo":{"remainingFraction":0.9}}]}}})").object();
    const auto snap = QuoParsers::parseAgyUserStatus(root);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("Claude"));
    QCOMPARE(snap.limits[0].used, 60.0);
}

void TestQuoParsers::opencodeRegexAndJson() {
    const QString text = QStringLiteral(
        R"(... "rollingUsage":{"usagePercent":33.5,"resetInSec":18000} ...
            "weeklyUsage":{"usagePercent":61.0,"resetInSec":518400} ...)");
    const auto snap = QuoParsers::parseOpenCodeSubscription(text);
    QCOMPARE(snap.limits.size(), 2);
    QCOMPARE(snap.limits[0].label, QStringLiteral("5h"));
    QCOMPARE(snap.limits[0].used, 33.5);
    QCOMPARE(snap.limits[1].label, QStringLiteral("Weekly"));
    // JSON bien formado también vale
    const auto snap2 = QuoParsers::parseOpenCodeSubscription(
        QStringLiteral(R"({"weeklyUsage":{"usagePercent":10.0,"resetInSec":100}})"));
    QCOMPARE(snap2.limits.size(), 1);
}

QTEST_GUILESS_MAIN(TestQuoParsers)
#include "test_quoparsers.moc"
```
Registrar: nuevo ejecutable enlazando `quoparsers.cpp provider.cpp logging.cpp` (mismo patrón que `test_parsers`).

- [x] **Paso 2: Compilar y verificar que falla**

Run: `cmake -B build && cmake --build build --target test_quoparsers -j4`
Expected: FAIL — `quoparsers.h: No such file`.

- [x] **Paso 3: Implementar** — mover, sin cambiar lógica:
  - `parseCodexRateLimits`: cuerpo actual de `handleLine()` (l.172-238 de `codexprovider.cpp`, lambda `parseWin` incluida).
  - `parseAgyQuotaSummary`/`parseAgyUserStatus`: cuerpos de `applyQuotaSummary` (l.272-315) / `applyUserStatus` (l.317-359) de `antigravityprovider.cpp`.
  - `parseOpenCodeSubscription`: la lambda `grab` + montaje del snapshot (l.155-200 de `opencodeprovider.cpp`).
  Los métodos originales quedan como adaptadores: llaman al parser libre y, si el snapshot viene vacío, el caller conserva su `fail(...)` actual. `QuoParsers::parseAgyUserStatus` incluye el bloque de curado `pick("claude"/"pro"/"flash")`.

- [x] **Paso 4: Tests en verde**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: 6/6 PASS.

- [x] **Paso 5: Commit**

```bash
git add src/quoparsers.* src/codexprovider.cpp src/antigravityprovider.cpp src/opencodeprovider.cpp src/CMakeLists.txt tests/test_quoparsers.cpp tests/CMakeLists.txt
git commit -m "refactor(parsers): extract Codex/Antigravity/OpenCode parsers + unit tests"
```

---

### Tarea 7: Paletas single-source (ARQ-04a)

**Files:**
- Modify: `contents/ui/config/ConfigAppearance.qml` (importar `../colorThemes.js`, borrar el literal `palettes` inline de l.43-79)

**Interfaces:**
- Consumes: `colorThemes.js` → `families`, `variants(family)` (mismo shape `{name, colors}`).
- Produces: `page.palettes` y `page.familyVariants(fam)` con el mismo contrato que hoy.

- [x] **Paso 1: Sustituir el literal inline**

Arriba: `import "../colorThemes.js" as ColorThemes`. Reemplazar el bloque `readonly property var palettes: ({...})` por:
```qml
readonly property var palettes: ColorThemes.families
function familyVariants(fam) {
    return ColorThemes.variants(fam) || ColorThemes.variants("pastel") || []
}
```
(El nombre/casing real debe ajustarse a la API exportada por `colorThemes.js`: `families`/`variants()`.)

- [x] **Paso 2: Verificación manual del diálogo de configuración**

Run: `./scripts/install-update.sh --user` y abrir Configurar → Apariencia → (Avanzado) fuente de color "palette": familias y variantes listan igual que antes.
Expected: familias pastel/neon/earth/ocean/sunset/mono/vibrant presentes; preview de swatches funciona. **Si el motor de config rechaza el import JS (justificación original del inline), revertir esta tarea y dejar definido `// keep in sync with colorThemes.js` en ambos archivos más un grep-check en CI manual.**

- [x] **Paso 3: Commit**

```bash
git add contents/ui/config/ConfigAppearance.qml
git commit -m "refactor(appearance): single-source palette data from colorThemes.js"
```

---

### Tarea 8: DRY helpers — `formatReset` y slug (ARQ-04b)

**Files:**
- Modify: `src/util.h` (nuevo `slugForProvider()`)
- Modify: `src/zaiprovider.cpp`, `src/minimaxprovider.cpp` (usar `formatResetFromSecs`)
- Modify: `src/provider.cpp`, `src/providerregistry.cpp` (usar `slugForProvider`)

**Interfaces:**
- Produces: `inline QString slugForProvider(QString name)` en `util.h` — lowercase, quita `.`, espacios→`_`.

- [x] **Paso 1: Implementar**

`util.h`:
```cpp
/// "Z.ai" → "zai", "Claude Code" → "claude_code". Shared by Provider,
/// ProviderRegistry and asset resolution.
inline QString slugForProvider(QString name) {
    name = name.toLower();
    name.replace(QLatin1Char('.'), QLatin1String());
    name.replace(QLatin1Char(' '), QLatin1String("_"));
    return name;
}
```
En `zaiprovider.cpp` y `minimaxprovider.cpp`: borrar las lambdas `formatReset` locales y llamar `formatResetFromSecs((epochMs / 1000) - QDateTime::currentSecsSinceEpoch())`. En `provider.cpp` (4 ocurrencias del patrón toLower/replace) y `providerregistry.cpp::enableKey`, usar `slugForProvider`.

Atención: `provider.cpp:54-55` (iconos) usa espacio→`""` (sin guion bajo) — NO es el mismo slug; dejar intacto y comentar la diferencia.

- [x] **Paso 2: Build + tests**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: PASS (el enableKey debe devolver valores idénticos: `provider_enabled_zai` etc.).

- [x] **Paso 3: Commit**

```bash
git add src/util.h src/zaiprovider.cpp src/minimaxprovider.cpp src/provider.cpp src/providerregistry.cpp
git commit -m "refactor: share slug + reset-formatting helpers (DRY)"
```

---

### Tarea 9: Librería bash compartida para el restart de plasmashell (ARQ-04c)

**Files:**
- Create: `scripts/lib/plasmashell-restart.sh`
- Modify: `scripts/install.sh`, `scripts/install-update.sh`, `scripts/uninstall.sh` (sustituir bloques duplicados por `source`)

**Interfaces:**
- Produces: `restart_plasmashell_with_qml <qml_base>` y `write_qml_dropin <qml_base>` (bash, fuente única).

- [x] **Paso 1: Mover el bloque `restart_plasmashell_with_qml()` de `install.sh` (l.177-255) + el drop-in de `install-update.sh` (l.87-97) a `scripts/lib/plasmashell-restart.sh`, exportando ambas funciones.**

- [x] **Paso 2: En `install.sh` e `install-update.sh`: borrar los bloques duplicados y hacer `source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/plasmashell-restart.sh"`.

- [x] **Paso 3: Verificar**

Run: `bash -n scripts/install.sh scripts/install-update.sh scripts/lib/plasmashell-restart.sh && ./scripts/install.sh --check && ./scripts/install-update.sh --user`
Expected: sintaxis OK; check en verde; plasmashell reiniciado con el widget vivo.

- [x] **Paso 4: Commit**

```bash
git add scripts/
git commit -m "refactor(scripts): share plasmashell restart/drop-in logic (DRY)"
```

---

### Tarea 10: Caché de resolución de iconos (ARQ-09)

**Files:**
- Modify: `src/provider.h` (`mutable QHash<QString,QString> m_iconCache;`)
- Modify: `src/provider.cpp` (`brandIconPathForTheme` con caché solo de aciertos)

- [x] **Paso 1: Implementar**

En `brandIconPathForTheme()`, al inicio:
```cpp
    // Icon paths are resolved by probing the FS (~96 stat calls worst case);
    // QML queries this per repaint. Cache hits only — a package installed
    // after startup can still appear on first successful resolve.
    const QString cacheKey = m_name + QLatin1Char('|') + theme;
    const auto it = m_iconCache.constFind(cacheKey);
    if (it != m_iconCache.constEnd())
        return it.value();
```
y antes de `return p;`: `m_iconCache.insert(cacheKey, p);`

- [x] **Paso 2: Build + tests en verde; commit `perf(provider): cache brand icon path resolution`**

---

### Tarea 11: Estilos ASCII reales (ARQ-07) + tests

**Files:**
- Modify: `contents/ui/UsageUiModel.js` (nuevo `asciiMeter(style, cells, remainingPercent)`)
- Modify: `contents/ui/components/PanelQuotaIndicator.qml` (usar el helper)
- Test: `tests/test_uimodel.cpp` (casos nuevos)

**Interfaces:**
- Produces: `asciiMeter(style, cells, pct)` → `"[###---]"`, `"[●●○○]"`, `"[⣿⣀]"`, `"[██░░]"`; `pct < 0` → `"[—]"`.

- [x] **Paso 1: Test que falla**

En `tests/test_uimodel.cpp`, slots nuevos:
```cpp
void testAsciiMeter_styles() {
    QJSEngine engine;
    const QJSValue model = loadModel(engine);
    QJSValue fn = model.property("asciiMeter");
    QVERIFY(fn.isCallable());
    QCOMPARE(fn.call({QStringLiteral("hash"), 4, 50.0}).toString(), QStringLiteral("[##--]"));
    QCOMPARE(fn.call({QStringLiteral("dots"), 4, 75.0}).toString(),
             QString::fromUtf8("[●●●○]"));
    QCOMPARE(fn.call({QStringLiteral("braille"), 2, 100.0}).toString(),
             QString::fromUtf8("[⣿⣿]"));
    QCOMPARE(fn.call({QStringLiteral("blocks"), 4, 50.0}).toString(),
             QString::fromUtf8("[██░░]"));
    QCOMPARE(fn.call({QStringLiteral("ascii"), 4, 50.0}).toString(),
             QString::fromUtf8("[██░░]")); // legacy alias
    QCOMPARE(fn.call({QStringLiteral("hash"), 4, -1.0}).toString(),
             QString::fromUtf8("[—]"));
}
```

- [x] **Paso 2: Verificar que falla**

Run: `cmake --build build --target test_uimodel -j4 && ./build/tests/test_uimodel`
Expected: FAIL — `fn.isCallable() == false`.

- [x] **Paso 3: Implementar en `UsageUiModel.js`**

```js
// ASCII-family meter. styles: blocks|ascii (█░), hash (#-), dots (●○),
// braille (⣿⣀). pct < 0 renders a no-data placeholder.
function asciiMeter(style, cells, remainingPercent) {
    if (remainingPercent === null || remainingPercent === undefined
        || isNaN(remainingPercent) || remainingPercent < 0)
        return "[—]"
    var n = Math.max(1, Math.round(cells || 8))
    var f = Math.round(n * Math.max(0, Math.min(100, remainingPercent)) / 100)
    var glyphs = { hash: ["#", "-"], dots: ["●", "○"], braille: ["⣿", "⣀"] }
    var g = glyphs[style] || ["█", "░"]
    var s = "["
    for (var i = 0; i < n; ++i) s += (i < f) ? g[0] : g[1]
    return s + "]"
}
```
Y en `PanelQuotaIndicator.qml` (rama ASCII, l.236-244): `text: Model.asciiMeter(root.meterStyle, root.asciiCells, root.pctValue)`.

- [x] **Paso 4: Tests en verde**

Run: `cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: PASS (incluido `testAsciiMeter_styles`).

- [x] **Paso 5: Commit**

```bash
git add contents/ui/UsageUiModel.js contents/ui/components/PanelQuotaIndicator.qml tests/test_uimodel.cpp
git commit -m "feat(panel): real hash/dots/braille meter styles (were dead options)"
```

---

### Tarea 12: i18n — catálogo compilado + extracción completa + `tr()` en C++ (ARQ-05)

**Files:**
- Modify: `CMakeLists.txt` (compilar `po/`)
- Modify: `Messages.sh` (todos los `src/*.cpp`)
- Modify: `src/*.cpp` (envolver strings de `setStatusMessage`/`fail` con `QCoreApplication::translate`)

**Interfaces:**
- Produces: catálogo `aiusage` instalado bajo el locale dir del prefijo; dominio de contexto C++ = `"Providers"`.

- [x] **Paso 1: Compilar traducciones en `CMakeLists.txt`, dentro del `if(ECM_FOUND)`:**
```cmake
if(COMMAND ecm_install_po_files_as_qm)
    ecm_install_po_files_as_qm(po)
endif()
```

- [x] **Paso 2: `Messages.sh` — extraer todos los C++:**
```bash
$EXTRACT_CPP src/*.cpp >> rc.cpp || true
```

- [x] **Paso 3: `tr()` en C++** — en cada `setStatusMessage(QStringLiteral("..."))`/`fail(...)` visible en UI, envolver:
```cpp
setStatusMessage(QCoreApplication::translate("Providers", "Add API key in Settings"));
```
(#include <QCoreApplication> donde falte. Regla: mensajes visibles en UI sí; `qWarning/qCDebug` no.)

- [x] **Paso 4: Regenerar catálogo y verificar carga real**

Run: `msgmerge -U po/es/aiusage.po <(xgettext …)` vía `Messages.sh`, `cmake --install build`, luego `LANGUAGE=es plasmoidviewer -a io.github.mfarro1522.aiusage` con el popup abierto.
Expected: strings del popup en español; `ls ~/.local/share/locale/es/LC_MESSAGES/` contiene el catálogo. **Si el motor QML del plasmoid exige dominio `plasma_applet_io.github.mfarro1522.aiusage`: renombrar `po/es/aiusage.po` al dominio esperado y ajustar.**

- [x] **Paso 5: Commit `feat(i18n): build + install Spanish catalog, translate C++ status strings`**

---

### Tarea 13: Naming y versión coherentes (ARQ-06)

**Files:**
- Modify: `CMakeLists.txt` (`planfuel_resolve_qmldir`→`aiusage_resolve_qmldir`, `PLANFUEL_*`→`AIUSAGE_*`, define de versión)
- Modify: `src/CMakeLists.txt` (uso del nuevo nombre + `AIUSAGE_VERSION_STRING`)
- Modify: `src/codexprovider.cpp` (clientInfo: nombre `aiusage`, versión del proyecto)
- Modify: `src/plugin.cpp`, `src/qmldir` (`AiusageQmlPlugin`)
- Modify: `scripts/install.sh`, `scripts/install-update.sh`, `scripts/uninstall.sh` (`qml-aiusage.{conf,sh}`; borrar también los `qml-planfuel.*` antiguos)
- Modify: `package/io.github.mfarro1522.aiusage.metainfo.xml` (release 0.4.0)

- [x] **Paso 1: Versión única desde CMake**

`CMakeLists.txt` (root), tras `add_subdirectory(src)` añadir al target vía `src/CMakeLists.txt`:
```cmake
target_compile_definitions(aiusage_qmlplugin PRIVATE
    AIUSAGE_VERSION_STRING="${PROJECT_VERSION}")
```
En `codexprovider.cpp` `onStarted()`:
```cpp
    QJsonObject clientInfo{{QStringLiteral("name"), QStringLiteral("aiusage")},
                           {QStringLiteral("version"), QStringLiteral(AIUSAGE_VERSION_STRING)}};
```

- [x] **Paso 2: Renames** — `planfuel_resolve_qmldir`→`aiusage_resolve_qmldir` (aceptar `PLANFUEL_QMLDIR` viejo como fallback de compat); `CuotasQmlPlugin`→`AiusageQmlPlugin` en `plugin.cpp` y línea `classname` de `qmldir`; en scripts escribir `qml-aiusage.conf`/`qml-aiusage.sh` y en `uninstall.sh` borrar ambos pares (`qml-planfuel.*` y `qml-aiusage.*`).

- [x] **Paso 3: AppStream release**

En el `.metainfo.xml`, antes de `<release version="0.3.0"…>`:
```xml
    <release version="0.4.0" type="stable" date="2026-07-28">
      <description>
        <p>Servable metric in %, update scripts with systemd-managed restart,
          recover-from-suspend watchdog, panel auto-width.</p>
      </description>
    </release>
```

- [x] **Paso 4: Build + tests + appstream**

Run: `cmake -B build && cmake --build build -j"$(nproc)" && ctest --test-dir build --output-on-failure`
Expected: PASS incluyendo `appstreamtest`.

- [x] **Paso 5: Commit `chore: unify naming on aiusage + single-source version + 0.4.0 release notes`**

---

### Tarea 14: Limpieza final + aislamiento de tests (ARQ-12 + S-05)

**Files:**
- Modify: `src/providerregistry.cpp` (borrar `if` vacío l.296-298)
- Modify: `src/httpprovider.cpp` (quitar `Content-Type` del GET, l.41)
- Modify: `contents/ui/main.qml` (piso 60 s en el Timer, l.137)
- Modify: `tests/test_parsers.cpp`, `tests/test_uimodel.cpp` (main con XDG aislado)

- [x] **Paso 1: Cleanups** (borrar/comentar según arriba; en `main.qml`: `interval: Math.max(60, cfg.refresh_interval || 60) * 1000`).

- [x] **Paso 2: Aislamiento** — en ambos mains, al principio de `main()`... como usan `QTEST_GUILESS_MAIN`, sustituir por main explícito:
```cpp
int main(int argc, char **argv) {
    // Tests must never touch the developer's real ~/.config/aiusage or cache.
    qputenv("XDG_CONFIG_HOME", "/tmp/aiusage-test-config");
    qputenv("XDG_DATA_HOME", "/tmp/aiusage-test-data");
    TestParsers tc;
    return QTest::qExec(&tc, argc, argv);
}
```

- [x] **Paso 3: Build + `ctest` verde; commit `chore: remove dead code, align refresh floor, isolate test HOME`**

---

## 3. Autorevisión del plan

- **Cobertura:** S-01→T4, S-02→decisión/T2, S-03→T5, S-04→T1, S-05→T14, S-06→documentado ✓. ARQ-01→T3, ARQ-02→T1, ARQ-03→T2, ARQ-04→T7/T8/T9, ARQ-05→T12, ARQ-06→T13, ARQ-07→T11, ARQ-08→T6, ARQ-09→T10, ARQ-11→T4, ARQ-12→T14 ✓ sin huecos.
- **Placeholders:** cada paso trae código/comandos reales; las únicas incertidumbres externas (import JS en config — T7; dominio de traducción QML — T12) tienen criterio de verificación y fallback explícitos.
- **Consistencia de tipos:** `QuoParsers::*` devuelven `UsageSnapshot`; los adaptadores conservan los `fail()` actuales; `asciiMeter` consume `pctValue` (int, −1 = sin datos) coherentemente con `roundedPercent`.
- **Fuera de alcance deliberado:** KWallet/QKeychain (§1.4), análisis dinámico/fuzzing, rediseño del layout del popup.
