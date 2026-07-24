# Ancho compacto automático Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hacer que el ancho del widget compacto de KDE Plasma se adapte automáticamente a cada estilo de indicador, con un modo manual opcional que conserve `compact_width`.

**Architecture:** Añadir una preferencia persistente `compact_auto_width` activada por defecto. `main.qml` será la fuente única de verdad para calcular el ancho efectivo según estilo y contenido visible; el modo manual usará `compact_width`. La configuración expondrá el selector Auto/Manual y el preview seguirá recibiendo los valores visuales existentes sin cambiar el popup.

**Tech Stack:** KDE Plasma Plasmoid, QML, QtQuick Layouts, KConfig XML, CMake/CTest si existen pruebas del proyecto.

## Global Constraints

- El modo automático estará activado por defecto.
- El modo manual respetará `compact_width`.
- Cada estilo tendrá una regla de ancho específica.
- El ancho automático nunca cortará el contenido visible.
- No modificar el ancho ni el comportamiento del popup expandido.
- Conservar los ajustes de icono, círculo, barra y ASCII.

---

### Task 1: Persistir y exponer el modo Auto/Manual

**Files:**
- Modify: `contents/config/main.xml:14-23`
- Modify: `contents/ui/config/ConfigAppearance.qml:10-19,119-127,477-517`

**Interfaces:**
- Produces persisted key `compact_auto_width: Bool`, default `true`.
- Produces config property `cfg_compact_auto_width: bool` consumed by `main.qml` and the settings UI.

- [ ] **Step 1: Add the failing configuration assertion/check**

Inspect the project’s existing build/config validation command and add the new key to the same validation fixture or test if one exists. If no configuration test exists, use the XML parser in the verification step to assert the entry name, type, and default.

- [ ] **Step 2: Run the configuration check before implementation**

Run:

```fish
cmake --build build --target test
```

Expected before the change: the new-key assertion is absent or fails because `compact_auto_width` is not declared.

If this repository has no `build/` directory or `test` target, record that and use the XML parser check in Task 4 instead of inventing a test framework.

- [ ] **Step 3: Add the persisted key and QML property**

In `contents/config/main.xml`, after `compact_width`, add:

```xml
<entry name="compact_auto_width" type="Bool"><default>true</default></entry>
```

In `ConfigAppearance.qml`, add beside the compact properties:

```qml
property bool cfg_compact_auto_width
```

Set it to `true` in both `resetToDefaults()` and any fresh-default path. Do not alter saved user values during migration.

- [ ] **Step 4: Add the Auto/Manual control in the advanced panel**

Insert a checkbox immediately before the width label/slider:

```qml
CheckBox {
    text: i18n("Adjust widget width automatically")
    checked: cfg_compact_auto_width
    onToggled: cfg_compact_auto_width = checked
}
```

Make the manual width controls communicate their inactive state without changing the stored value:

```qml
Label {
    text: cfg_compact_auto_width
          ? i18n("Widget width: automatic")
          : i18n("Widget width: %1 px", cfg_compact_width)
    opacity: 0.7
}
Slider {
    Layout.fillWidth: true
    enabled: !cfg_compact_auto_width
    from: 48; to: 280; stepSize: 4
    value: cfg_compact_width
    onMoved: cfg_compact_width = Math.round(value)
}
```

- [ ] **Step 5: Run the config check and commit**

Run the available configuration/build check. Expected: XML parses and the QML configuration page has no syntax errors.

```fish
git diff --check
git add contents/config/main.xml contents/ui/config/ConfigAppearance.qml
git commit -m "feat(config): add automatic compact width mode"
```

---

### Task 2: Implement style-aware effective width in `main.qml`

**Files:**
- Modify: `contents/ui/main.qml:70-97,155-169`

**Interfaces:**
- Consumes: `cfg.compact_auto_width`, existing compact visibility/size settings.
- Produces: `compactContentWidth()` returning the effective preferred/minimum width for the current style.

- [ ] **Step 1: Define the failing width cases**

Before changing the function, manually evaluate the current implementation for these cases and record the mismatch:

```text
circle + icon hidden + percent hidden + circleSize 18 => current width remains larger than content
bar + icon hidden + percent visible + auto => current width is tied to compact_width
manual mode + compact_width 160 => expected exact preferred width 160
```

- [ ] **Step 2: Run a minimal QML/static check showing the current behavior**

Use the project’s existing QML test command if present. Otherwise run:

```fish
git grep -n "compactContentWidth\|compact_width" -- contents/ui/main.qml contents/ui/config/ConfigAppearance.qml
```

Expected: the current function has no Auto/Manual branch and the bar returns `compact_width` directly.

- [ ] **Step 3: Replace the width helper with explicit automatic/manual branches**

Use this shape in `main.qml`:

```qml
function compactAutoContentWidth() {
    const style = compactStyle
    const pad = 8
    const gap = 6
    let width = pad

    if (cfg.compact_show_icon !== false)
        width += (cfg.compact_icon_size || 22) + gap
    if (cfg.compact_show_name)
        width += 52 + gap

    if (style === "circle")
        width += (cfg.compact_circle_size || 18)
    else if (style === "text")
        width += 58
    else if (style === "minimal")
        width += 26
    else if (style === "blocks" || style === "ascii" || style === "hash"
             || style === "dots" || style === "braille")
        width += Math.max(48, ((cfg.ascii_width || 8) + 2) * 8)
    else
        width += Math.max(28, (cfg.compact_width || 120) - 48)

    if (cfg.compact_show_percent !== false && style !== "text" && style !== "minimal")
        width += gap + 30

    return Math.ceil(Math.max(28, width + pad))
}

function compactContentWidth() {
    if (!cfg.compact_auto_width)
        return Math.max(48, cfg.compact_width || 120)
    return compactAutoContentWidth()
}
```

The bar branch deliberately derives a compact content width in Auto mode rather than using the manual target as the total width. It must still provide enough room for the indicator and visible percentage.

- [ ] **Step 4: Make Layout hints honor the selected mode consistently**

Replace the current compact geometry bindings with:

```qml
Layout.preferredWidth: root.compactContentWidth()
Layout.minimumWidth: root.compactContentWidth()
Layout.maximumWidth: root.compactContentWidth()
```

Keep the existing height rules unchanged. Do not modify `expandedContentWidth()` or `fullRepresentation`.

- [ ] **Step 5: Run static checks and commit**

Run:

```fish
git diff --check
qmlformat --check contents/ui/main.qml
```

If `qmlformat` is unavailable, use the project’s normal QML lint/build command and report that fallback. Expected: no whitespace errors and no QML parse errors.

```fish
git add contents/ui/main.qml
git commit -m "fix(panel): calculate compact width from visible content"
```

---

### Task 3: Keep configuration defaults and preview behavior coherent

**Files:**
- Modify: `contents/ui/config/ConfigAppearance.qml:99-116,119-149,271-289,325-343,480-517`
- Inspect/modify: `contents/ui/config/AppearancePreview.qml` only if its root geometry needs the new mode to mirror the panel.

**Interfaces:**
- Consumes: `cfg_compact_auto_width`.
- Produces: style changes that do not unexpectedly overwrite the user’s Auto/Manual selection; preview geometry matching automatic width rules.

- [ ] **Step 1: Add a regression check for style changes**

Verify the intended state transitions:

```text
fresh defaults: compact_auto_width == true
select Circle: auto mode remains true; circle size is preserved/minimum is applied
select Bar: auto mode remains true; bar width is not forced into manual mode
uncheck Auto: width slider becomes enabled and controls compact_width
```

- [ ] **Step 2: Adjust style defaults so they do not force a manual width**

In `applyCompactStyleDefaults(style)`, retain safe style-specific defaults for visual sizes, but do not use `cfg_compact_width = ...` as an implicit mode switch. If preserving the existing configured width is important for manual users, leave it untouched; if a fresh style needs a baseline, only assign it when `!cfg_compact_auto_width` and the existing width is invalid.

Recommended form:

```qml
if (s === "circle") {
    if (!cfg_compact_auto_width && (!cfg_compact_width || cfg_compact_width < 48))
        cfg_compact_width = 72
    cfg_compact_circle_size = Math.max(cfg_compact_circle_size || 0, 18)
    cfg_compact_show_percent = true
} else if (s === "text") {
    if (!cfg_compact_auto_width && (!cfg_compact_width || cfg_compact_width < 48))
        cfg_compact_width = 90
    cfg_compact_show_percent = false
} else if (s === "minimal") {
    if (!cfg_compact_auto_width && (!cfg_compact_width || cfg_compact_width < 48))
        cfg_compact_width = 56
    cfg_compact_show_percent = false
} else if (["blocks", "ascii", "hash", "dots", "braille"].indexOf(s) >= 0) {
    if (!cfg_compact_auto_width && (!cfg_compact_width || cfg_compact_width < 48))
        cfg_compact_width = 130
    if (!cfg_ascii_width) cfg_ascii_width = 8
} else if (!cfg_compact_width || cfg_compact_width < 48) {
    cfg_compact_width = 120
}
```

- [ ] **Step 3: Pass Auto/Manual state into the preview if needed**

If `AppearancePreview.qml` owns its own width, add a property:

```qml
property bool autoWidth: true
```

and bind its root/layout width to the same style-aware calculation. Otherwise leave the component unchanged because the preview already sizes itself from `implicitWidth`.

At the call site, pass:

```qml
autoWidth: cfg_compact_auto_width
```

Do not duplicate a second independent width algorithm if the preview can consume the calculated width from its parent.

- [ ] **Step 4: Verify all style and visibility combinations**

Run the project’s QML/build checks, then manually exercise:

- Circle with icon on/off and percent on/off.
- Bar with icon on/off and percent on/off.
- Text, minimal, blocks, hash, dots, and braille.
- Horizontal and vertical panel orientation.
- Auto toggled off, manual width changed, then style changed.

Expected: automatic widths shrink for circle/icon-only cases, bars remain usable, manual width remains fixed, and no indicator is clipped.

- [ ] **Step 5: Commit the preview/default changes**

```fish
git diff --check
git add contents/ui/config/ConfigAppearance.qml contents/ui/config/AppearancePreview.qml
git commit -m "fix(settings): keep compact width defaults mode-aware"
```

Only include `AppearancePreview.qml` if it was actually modified.

---

### Task 4: Full verification and review

**Files:**
- Inspect: `contents/config/main.xml`, `contents/ui/main.qml`, `contents/ui/config/ConfigAppearance.qml`, `contents/ui/config/AppearancePreview.qml`

- [ ] **Step 1: Run repository checks**

Run the available commands in fish:

```fish
git diff --check
cmake --build build
ctest --test-dir build --output-on-failure
```

If `build/` or `ctest` is unavailable, run the project’s documented build/install command and QML parser/linter available on the system. Do not claim tests passed when a command was unavailable.

- [ ] **Step 2: Validate configuration schema**

Confirm that `contents/config/main.xml` contains exactly one `compact_auto_width` Bool entry with default `true`, and that the QML property name matches `cfg_compact_auto_width`.

- [ ] **Step 3: Review layout contracts**

Confirm:

```text
compactRepresentation Layout.preferredWidth/minimumWidth/maximumWidth all use the effective width
manual mode uses compact_width
automatic mode does not use compact_width as the total width for circle/icon-only content
fullRepresentation remains unchanged
```

- [ ] **Step 4: Commit verification-only fixes if needed**

If verification exposes a syntax or binding issue, fix only that issue, rerun the failed command, and commit it separately:

```fish
git add <exact-files>
git commit -m "fix(panel): correct compact width binding"
```

- [ ] **Step 5: Inspect final status and history**

```fish
git status --short
git log --oneline -5
```

Expected: only intentional source/config changes remain, with no `.env` files touched.
