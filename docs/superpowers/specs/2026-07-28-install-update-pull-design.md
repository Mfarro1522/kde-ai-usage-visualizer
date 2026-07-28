# Diseño — `install-update.sh` con actualización desde origin (`--pull`)

**Fecha:** 2026-07-28
**Estado:** aprobado por el usuario (flujo general y decisión de flag)
**Ámbito:** `scripts/install-update.sh` únicamente

---

## 1. Contexto y problema

Hoy `install-update.sh` **recompila e instala el árbol de trabajo local tal
cual**, sin comprobar si existe una versión más nueva en el remoto. El nombre
"update" sugiere que instala la versión actual publicada, pero no hace
`git fetch` ni `git pull`: si el usuario quiere la última versión de
`origin/main` debe hacer pull a mano antes.

Objetivo: que el script pueda instalar realmente "la versión actual" del
remoto, de forma **opt-in y segura**, sin dejar de funcionar con árboles
sucios (este repo se edita a menudo con cambios sin commitear).

**Decisión ya tomada con el usuario:** fetch + aviso siempre, pull solo con
`--pull` y abortando si el tree está sucio.

## 2. Fuera de alcance

- `install.sh` (permanece como compilador/instalador puro del tree actual).
- Descarga de releases/tarballs de GitHub (el plugin requiere compilación
  local; git es la única fuente).
- Semántica de `--clean`, `--purge`, `--system` (sin cambios).
- Manejo de divergencias de historia (merge/rebase). Solo fast-forward.

## 3. Diseño

### 3.1 Flag nuevo

| Flag | Efecto |
|------|--------|
| `--pull` | Antes de instalar, actualiza el tree desde el upstream de la rama actual (`git pull --ff-only`). Aborta si el tree está sucio o el pull no es fast-forward. |

Interno/no documentado en ayuda: `AIUSAGE_NO_PULL_REEXEC=1` (variable de
entorno guardia contra bucles de re-ejecución, ver §3.3).

### 3.2 Aviso siempre visible (sin `--pull`)

Al inicio del script (tras parsear argumentos, antes de cualquier
limpieza):

1. `timeout 10 git fetch --quiet` (timeout de 10 s vía coreutils). Si falla
   (offline, sin remoto,
   sin upstream configurado), imprime un aviso no fatal:
   `==> (no se pudo comprobar origin — instalando desde el tree local)`
   y continúa.
2. Si el fetch funciona y `git rev-list --count HEAD..@{u}` > 0:
   ```
   ==> ⚠ Estás N commit(s) detrás del remoto — ejecuta con --pull para actualizar
   ```
   y continúa con la instalación local como hasta ahora.
3. Si está al día o por delante: silencio (salvo modo `--pull`).

### 3.3 Flujo con `--pull`

1. **Tree sucio → abortar.** Si `git status --porcelain` no está vacío,
   listar los archivos sucios y salir con código 1:
   `==> --pull requiere el tree limpio: commitea o stashea estos archivos:`
   No se instala nada (evita compilar algo distinto de lo que se acaba de
   pullar).
2. **Pull fast-forward:** `git pull --ff-only`.
   - Falla (divergencia, conflicto): mensaje claro, exit 1. Nunca merge ni
     rebase implícito.
   - "Already up to date": informar y continuar con la instalación normal.
3. **Pull con cambios → re-ejecución:** si el pull trajo commits, el script
   podría haberse modificado a sí mismo (bash lee el script sobre la marcha).
   Se re-ejecuta:
   ```bash
   AIUSAGE_NO_PULL_REEXEC=1 exec "$0" "$@"
   ```
   pasando los mismos argumentos. La variable guardia evita bucles
   infinitos si algo raro ocurre (el segundo pase ve `git pull` → "Already
   up to date" → continúa sin re-ejecutar).

### 3.4 Rama no-main

Todo opera sobre el upstream configurado de la rama actual (`@{u}`), nada
hardcodeado a `main`. Si la rama no tiene upstream, el fetch/warn de §3.2
cae en el camino "no se pudo comprobar" (aviso no fatal).

### 3.5 Ayuda (`-h`)

El bloque de uso del header se amplía con una línea:

```
#   ./scripts/install-update.sh --pull       # git pull --ff-only primero, luego instala
```

## 4. Archivos a tocar

- Modify: `scripts/install-update.sh` (parseo del flag, bloque fetch/warn,
  bloque pull+re-exec, línea de ayuda). Todo en ese archivo; sin librería
  nueva (la lógica es ~30 líneas y no la reutiliza nadie más).

## 5. Testing

1. `bash -n scripts/install-update.sh` — sintaxis.
2. **Escenario aislado** (repo git de juguete en `/tmp` con un "remoto"
   local desnudo):
   - a) Tree 1 commit detrás, sin `--pull` → aparece el aviso, no se hace
     pull, la instalación continuaría (se verifica solo el flujo git con un
     build stub).
   - b) Tree sucio + `--pull` → aborta con la lista de archivos y no toca
     nada.
   - c) Tree limpio y al día + `--pull` → "up to date" y continúa.
   - d) Tree limpio 1 detrás + `--pull` → pull hecho + re-exec (verificar
     vía variable guardia y salida).
3. **End-to-end real:** tras implementar, commit de este propio cambio,
   push, `/dev/null` — y en la siguiente actualización real del repo,
   `./scripts/install-update.sh --user --pull` debe traerla e instalarla.

## 6. Criterios de aceptación

- [ ] Sin `--pull`: comportamiento actual idéntico + aviso cuando hay
      commits pendientes.
- [ ] Con `--pull` y tree limpio detrás: actualiza y reinstala la versión
      del remoto.
- [ ] Con `--pull` y tree sucio: aborta sin tocar el sistema.
- [ ] Sin red: avisa y sigue funcionando (instalación local).
- [ ] `scripts/install.sh --check` y el resto de flujos intactos.
