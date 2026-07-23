# Plan de rediseño UI/UX — AI Usage Visualizer para KDE Plasma 6

> Estado del documento: propuesta de implementación  
> Fecha del análisis: 22 de julio de 2026  
> Base revisada: `b13c545` (`fix: scrollable config pages so all options are reachable`)  
> Alcance principal: representación compacta del panel, popup y contenido de las páginas de configuración  
> Fuera del alcance inicial: cambios en la obtención de cuotas y una ventana de configuración completamente personalizada

---

## 1. Resumen ejecutivo

La aplicación ya resuelve bien el problema funcional: detecta varios proveedores, actualiza sus cuotas, conserva el último dato válido, muestra ventanas de consumo y permite elegir distintas representaciones. El problema no es de capacidad, sino de producto visual:

- el popup presenta todos los datos con casi el mismo peso;
- el usuario debe comparar varias tarjetas para descubrir qué límite requiere atención;
- la selección de proveedor existe, pero la tarjeta seleccionada apenas cambia el flujo;
- hay demasiadas decisiones de apariencia expuestas sin una experiencia principal claramente curada;
- la configuración es funcional, pero larga, poco escaneable y visualmente cercana a un formulario técnico;
- los colores de marca dominan textos, bordes y medidores, lo que produce ruido y puede perder contraste con algunos temas;
- parte del mockup de referencia representa datos que el backend aún no proporciona.

La recomendación es adoptar una interfaz de **resumen primero y detalle bajo demanda**:

1. En el panel: un indicador compacto y adaptable que comunica el proveedor seleccionado y su cuota más ajustada.
2. En el popup: una cabecera breve, una alerta-resumen con el límite global más ajustado, un selector de proveedor y el detalle de un proveedor a la vez.
3. En configuración: filas de proveedor con icono, método de autenticación, estado, acción de edición y switch; apariencia organizada por decisiones de alto nivel con vista previa real.
4. En tematización: Plasma controla fondo, tipografía, contraste, escala y chrome. Los colores de marca se usan como señal, no como superficie principal.

El mockup debe tratarse como una referencia de jerarquía e interacción, no como una captura que haya que reproducir píxel por píxel. Una copia literal rompería la integración con temas oscuros, temas de alto contraste, escalado, fuentes grandes, paneles verticales y estilos distintos de Breeze.

---

## 2. Qué se revisó

### 2.1 Capturas actuales

- Configuración de proveedores.
- Configuración de apariencia.
- Representación compacta y popup sobre un tema translúcido/“liquid glass”.

### 2.2 Mockups de referencia

- Popup claro con resumen del límite más ajustado.
- Selector segmentado por proveedor.
- Detalle de un proveedor con anillo, ventanas y barras.
- Bloque de tendencia de 30 días.
- Configuración de proveedores mediante tarjetas/filas.
- Configuración de apariencia con tema, acento, densidad, forma y vista previa.

### 2.3 Código relevante

- `contents/ui/main.qml`: representación compacta, popup, selección y acciones.
- `contents/ui/ProviderCard.qml`: tarjeta actual por proveedor.
- `contents/ui/UsageMeter.qml`, `CircleMeter.qml`, `CapsuleBar.qml`, `AsciiMeter.qml`: medidores.
- `contents/ui/config/Config.qml`: proveedores y credenciales.
- `contents/ui/config/ConfigAppearance.qml`: opciones visuales.
- `contents/config/main.xml`: esquema de configuración.
- `src/provider.h/.cpp`: modelo de cuota y caché.
- `src/providerregistry.h/.cpp`: proveedores habilitados, refresco y ajustes.
- `contents/ui/colorThemes.js`: paletas y valores por defecto.
- Pruebas C++ y documentación de instalación.

### 2.4 Estado técnico de base

En la revisión inicial:

- `appstreamtest`: correcto.
- `parser_tests`: correcto.
- El árbol de trabajo estaba limpio antes de crear este documento.
- Plasma mínimo declarado: 6.0.
- Qt mínimo declarado: 6.5.

---

## 3. Límites reales de una configuración de plasmoide

La ventana de preferencias de las capturas tiene dos capas:

```text
Plasma/KDE controla
├── barra de título
├── tamaño y marco de la ventana
├── navegación lateral de categorías
├── páginas estándar como Atajos y Acerca de
└── botones Aceptar / Aplicar / Cancelar

El plasmoide controla
├── nombre e icono de sus categorías
├── contenido de Proveedores
└── contenido de Apariencia
```

Por tanto:

- **Sí se puede** acercar el contenido de Proveedores y Apariencia al mockup.
- **No conviene ni se debe** dibujar una segunda barra lateral, otra barra de título o botones Aceptar/Cancelar dentro de las páginas.
- La navegación exterior no será idéntica al mockup en todos los temas. Eso es una ventaja: seguirá siendo coherente con el escritorio del usuario.
- El popup sí admite un rediseño profundo, pero su fondo exterior debe seguir siendo el fondo nativo que Plasma dibuja para `fullRepresentation`.

---

## 4. Análisis de la situación actual

### 4.1 Fortalezas que deben conservarse

#### Funcionalidad y arquitectura

- El backend y la UI están razonablemente separados.
- La interfaz QML consume un contrato pequeño: proveedor, estado, límites, timestamp, disponibilidad e icono.
- La caché muestra el último valor válido y evita un popup vacío al iniciar.
- Los proveedores deshabilitados no aparecen en el popup.
- El widget ya reacciona a cambios realizados desde el proceso separado de configuración.
- La lógica de cuotas no necesita reescribirse para completar el rediseño principal.

#### Integración KDE ya existente

- El popup no dibuja un fondo sólido general; Plasma conserva el chrome y la translucidez nativos.
- Se usan colores de `Kirigami.Theme` en varias superficies.
- Se usan iconos del tema para acciones como refrescar y configurar.
- Las páginas de configuración ya son desplazables.
- El proyecto usa `i18n(...)`, lo que permite preparar una localización coherente.

#### Flexibilidad

- Existen estilos de barra, anillo, texto, ASCII y variantes densas.
- Existen colores de marca, color de resaltado del sistema y paletas.
- Ya hay ancho, densidad, borde y radio configurables.

No se recomienda eliminar estas capacidades de inmediato. Se recomienda dejar de presentarlas todas como si fueran igualmente importantes.

### 4.2 Problemas del popup actual

#### Jerarquía

Todas las tarjetas tienen una estructura y un peso muy similares. El usuario abre el popup y recibe tres o más bloques completos, pero no una respuesta inmediata a la pregunta principal:

> “¿Qué cuota está más cerca de agotarse?”

La cabecera actual solo dice “AI Usage”. No resume estado global, número de proveedores, antigüedad o errores parciales.

#### Selección de proveedor poco aprovechada

`selectedProvider` existe y las tarjetas son clicables, pero en el modo de tarjetas seleccionar una:

- cambia un borde;
- cambia el proveedor que se ve en el panel;
- no reduce contenido;
- no abre una vista de detalle diferente.

La selección parece más importante visualmente de lo que es funcionalmente.

#### Exceso de color

El color del proveedor se usa simultáneamente en:

- nombre;
- porcentaje;
- barras;
- bordes seleccionados;
- algunos iconos.

En el tema mostrado se ve expresivo, pero en temas claros, monocromos, de alto contraste o con colores de marca muy luminosos puede perder legibilidad. El color de marca debe indicar identidad y progreso, no reemplazar el color semántico de texto.

#### Densidad y repetición

Cada tarjeta repite:

- icono y nombre;
- porcentaje principal;
- etiqueta y porcentaje por ventana;
- barra;
- reset;
- actualización.

Con tres proveedores aún funciona; con seis, el popup crece demasiado y la comparación se vuelve más lenta.

#### Estados operativos

Los estados de carga, error, no disponible, sin datos y dato cacheado están contemplados, pero no forman un sistema visual uniforme. “Updated just now” se presenta en cada tarjeta, aunque al usuario le interesa primero el estado global y luego las excepciones.

#### Controles del pie

Los botones personalizados `GlassButton` intentan encajar con un tema translúcido concreto. Funcionan, pero duplican parte del comportamiento y estilo de controles nativos. En otros temas pueden parecer una capa adicional, especialmente por sus fondos y bordes con alfa calculado a mano.

### 4.3 Problemas de la representación compacta

- El cálculo de medidas usa muchos valores fijos (`16`, `26`, `52`, etc.).
- La distribución está pensada principalmente para un panel horizontal.
- No hay una estrategia explícita para panel vertical o espacio muy reducido.
- El anillo actual no muestra el porcentaje en su interior en la representación compacta; se añade otra etiqueta al lado.
- El proveedor seleccionado no se conserva expresamente como preferencia.
- Se toma `limits[0]`, no necesariamente el límite más ajustado.
- No existe un tratamiento especial para dato obsoleto, error parcial o ausencia de límites.

### 4.4 Problemas de configuración

#### Página Proveedores

- La página es una secuencia larga de checkboxes, textos auxiliares, campos y separadores.
- El método de autenticación aparece como texto secundario y no como atributo escaneable.
- Las API keys producen líneas visualmente muy largas.
- Los campos se guardan al perder foco (`onEditingFinished`), una interacción poco explícita para credenciales.
- “Setup needed” está separado del control principal y tiene un tratamiento propio.
- Los proveedores sin campos de configuración ocupan bastante altura para mostrar una explicación.
- La advertencia de seguridad compite visualmente con el mensaje introductorio.
- Los toggles se guardan de inmediato en el archivo de ajustes del backend, aunque la ventana exterior ofrece Aplicar y Cancelar. Esa diferencia de semántica debe documentarse o corregirse.

#### Página Apariencia

- Tiene más de 500 líneas y concentra datos, lógica, defaults y presentación.
- La definición de paletas está duplicada respecto de `colorThemes.js`.
- Expone demasiadas decisiones de bajo nivel antes de que exista una vista previa fiel.
- Varias opciones se muestran aunque no afecten al estilo seleccionado.
- Los sliders usan “px” y valores absolutos; esto invita a ajustar para una sola pantalla/tema.
- “Tema claro/oscuro” del mockup no debe copiarse literalmente: forzar solo el contenido dejaría el chrome de Plasma con otro tema y podría romper contraste.
- La vista previa actual de paleta solo muestra muestras de color; no permite evaluar el widget real.

### 4.5 Localización

Las capturas mezclan español e inglés. El código usa `i18n`, pero no hay en el árbol revisado un flujo completo de catálogo visible para traducir todas las cadenas del plasmoide.

Un rediseño visual que “vende” también necesita:

- un solo idioma por sesión;
- terminología estable;
- textos cortos;
- pluralización correcta;
- evitar cadenas construidas como `"% left"` fuera de una frase traducible.

### 4.6 Deuda de modelo de datos revelada por el mockup

El modelo actual expone:

```text
Provider
├── nombre, icono y color
├── estado, disponibilidad y mensaje
├── habilitado
├── lastUpdated
└── limits[]
    ├── label
    ├── used / total / unit
    ├── percent / remainingPercent
    └── resetDescription
```

No expone:

- plan (“Pro”);
- cuenta o correo;
- tokens consumidos acumulados;
- costo monetario;
- historial de 30 días;
- un estado global de sincronización;
- progreso global de una operación de refresco.

Por ello, estos elementos del mockup **no deben simularse con valores estáticos**.

---

## 5. Qué tomar del mockup y qué adaptar

| Elemento de referencia | Decisión | Motivo |
|---|---|---|
| Cabecera con título y refresco | Adoptar | Da contexto y una acción principal clara. |
| Subtítulo “N proveedores · sincronizado…” | Adoptar con estados reales | Resume salud y antigüedad. |
| Tarjeta “límite más ajustado” | Adoptar | Responde a la pregunta principal al abrir. |
| Selector segmentado por proveedor | Adoptar y hacerlo desplazable | Reduce ruido y escala hasta seis proveedores. |
| Un proveedor detallado a la vez | Adoptar | Mejora jerarquía y mantiene el popup acotado. |
| Anillo grande + barras | Adoptar con semántica corregida | El anillo mostrará el mínimo del proveedor, no una ventana arbitraria. |
| Tendencia de 30 días | Posponer | No existen datos ni semántica fiable para tokens/costo. |
| Filas de proveedores con switch | Adoptar dentro de la página nativa | Más escaneable que el formulario actual. |
| Tema Sistema/Claro/Oscuro | No adoptar en la primera versión | El contenido y el chrome podrían desincronizarse; se prioriza el tema de Plasma. |
| Selector de acento | Adaptar | Mantener Sistema, Marca y Paleta, con vista previa. |
| Densidad Cómoda/Compacta | Adoptar | Es una decisión comprensible y útil. |
| Forma Anillo/Barra/Icono | Adoptar y simplificar | Son opciones principales; ASCII pasa a “Avanzado”. |
| Chrome de ventana personalizado | No adoptar | Pertenece a Plasma/KWin. |
| Fondo claro fijo | No adoptar | Rompe temas oscuros y de alto contraste. |

---

## 6. Principios del rediseño

### 6.1 Nativo primero

- Plasma dibuja el fondo exterior del popup.
- Qt Quick Controls, Plasma Components y Kirigami dibujan controles interactivos.
- Los `Rectangle` personalizados se reservan para superficies que no tengan un componente nativo adecuado.
- Ningún color de fondo o texto principal se codifica como hexadecimal.

### 6.2 Color con funciones distintas

- **Texto:** `Kirigami.Theme.textColor`.
- **Texto secundario:** `Kirigami.Theme.disabledTextColor` o texto normal con opacidad prudente.
- **Separadores:** color semántico del tema.
- **Selección/foco:** `Kirigami.Theme.highlightColor`.
- **Error:** `negativeTextColor`.
- **Advertencia:** `neutralTextColor`, cuando esté disponible, o mensaje Kirigami.
- **Éxito/activo:** `positiveTextColor`, cuando sea apropiado.
- **Marca:** icono, punto, anillo y relleno de barra; no párrafos completos.

Si el color de marca no ofrece contraste suficiente, el texto se mantiene en el color del tema y la marca se presenta sobre una superficie tintada o solo en el medidor.

### 6.3 Escala antes que píxeles

Usar:

- `Kirigami.Units.smallSpacing`;
- `Kirigami.Units.largeSpacing`;
- `Kirigami.Units.gridUnit`;
- tamaños implícitos de controles;
- métricas de fuente de `Kirigami.Theme`;
- límites mínimos/máximos, no geometría fija para cada elemento.

Los pocos tamaños configurables deben entenderse como unidades lógicas y validarse con HiDPI. La documentación oficial de widgets de Plasma recomienda considerar `PlasmaCore.Units.devicePixelRatio` para tamaños persistidos.

### 6.4 Jerarquía antes que decoración

La modernidad debe venir de:

- prioridades claras;
- espacio consistente;
- agrupación;
- tipografía semántica;
- menos repetición;
- estados comprensibles;
- microinteracciones discretas.

No debe depender de blur, sombras intensas o una paleta “liquid glass”.

### 6.5 Veracidad de datos

- Nunca mostrar tendencia, costo, plan o cuenta si no existe en el contrato.
- Distinguir “actualizado”, “dato cacheado”, “actualizando” y “falló la actualización”.
- El porcentaje destacado siempre debe indicar qué ventana representa.
- “Más ajustado” significa el menor `remainingPercent` entre límites válidos.

### 6.6 Accesibilidad

- Navegación completa por teclado.
- Foco visible con el color de resaltado del sistema.
- Nombres accesibles para iconos y medidores.
- Texto además de color para error/advertencia.
- Objetivos interactivos con altura nativa, no áreas minúsculas.
- Contraste verificado en claro, oscuro y alto contraste.
- Soporte para fuentes grandes sin cortar porcentajes o resets.

---

## 7. Experiencia objetivo

### 7.1 Representación compacta del panel

#### Contenido por defecto

El indicador mostrará:

1. identidad del proveedor seleccionado;
2. porcentaje del límite más ajustado de ese proveedor;
3. estado de error/obsolescencia sin depender solo del color.

#### Comportamiento adaptable

```text
Espacio amplio, panel horizontal
└── icono/proveedor + anillo o barra + porcentaje opcional

Espacio medio
└── icono dentro o junto al anillo + porcentaje integrado

Panel vertical o espacio estrecho
└── solo anillo/icono; detalle completo en tooltip
```

El componente debe observar `Plasmoid.formFactor`, orientación y altura efectiva. No debe asumir 26 px.

#### Interacciones

- Clic principal: abrir/cerrar popup.
- Clic medio: refrescar, conservando el comportamiento actual.
- Rueda, opcional: cambiar proveedor solo si no entra en conflicto con Plasma.
- Tooltip:
  - proveedor;
  - límite más ajustado;
  - resto de ventanas;
  - antigüedad;
  - error o dato cacheado.

#### Selección persistente

Añadir `selected_provider` a la configuración no sensible.

Reglas:

- si sigue habilitado, conservarlo;
- si se deshabilita, seleccionar el primer proveedor habilitado con datos;
- si no hay habilitados, mostrar estado vacío;
- si reaparece, no cambiar automáticamente lo que el usuario seleccionó después.

### 7.2 Popup

#### Estructura propuesta

```text
┌──────────────────────────────────────────┐
│ AI Usage                         [↻]     │
│ ● 3 proveedores · actualizado ahora     │
│                                          │
│ [ resumen: Z.ai · Weekly · 53% ]         │
│                                          │
│ [ Z.ai ][ MiniMax ][ Codex ]  →          │
│                                          │
│ Z.ai                                     │
│ ┌────────┐  5h                100%       │
│ │  53%   │  ━━━━━━━━━━━━━━━━━━━━━        │
│ │ mínimo │  reinicia en 4 h 55 min       │
│ └────────┘  Weekly             53%       │
│             ━━━━━━━━━━━─────────          │
│             reinicia en 1 d 20 h         │
│                                          │
│ [ mensaje de estado, si hace falta ]     │
│──────────────────────────────────────────│
│ [↻ Actualizar]          [⚙ Configurar]   │
└──────────────────────────────────────────┘
```

#### Cabecera

- Título con nivel de encabezado correcto.
- Acción de refresco como `ToolButton` nativo.
- Durante refresco:
  - deshabilitar activaciones duplicadas;
  - mostrar estado ocupado de forma discreta;
  - no borrar el último dato válido.
- Subtítulo agregado:
  - número de proveedores habilitados;
  - timestamp conservador;
  - estado parcial si alguno falló.

No escribir “sincronizado ahora” si solo uno de tres proveedores se actualizó.

#### Resumen global

Calcular entre todos los proveedores habilitados con datos:

```text
critical = límite con menor remainingPercent
```

Mostrar:

- proveedor;
- etiqueta de ventana;
- porcentaje restante;
- reset, si existe;
- icono semántico discreto.

Estados:

- sin datos: mensaje de configuración;
- actualizando sin caché: placeholder;
- error parcial: resumen válido + aviso;
- todos con error: estado de recuperación y acción.

El umbral no debe convertir automáticamente un color de marca en rojo. La severidad debe ser configurable como lógica visual:

- normal: más de 40 %;
- atención: 15–40 %;
- crítico: menos de 15 %.

Estos valores se validarán con usuarios antes de exponerse como ajuste.

#### Selector de proveedor

- Basado en controles accesibles, no solo `MouseArea`.
- Icono o inicial, nombre y selección inequívoca.
- Desplazamiento horizontal cuando haya más proveedores de los que caben.
- Orden igual al registro actual, salvo que más adelante exista reordenamiento.
- El color de selección proviene del tema; el color de marca queda en el icono/punto.
- Cambiar de proveedor actualiza también la representación compacta.

#### Detalle del proveedor

- Nombre e icono.
- No mostrar plan/correo hasta que el backend los exponga.
- Anillo grande = límite más ajustado dentro del proveedor.
- Etiqueta debajo del anillo: “mínimo” o nombre de ventana.
- Lista de todas las ventanas a la derecha o debajo, según ancho.
- Porcentaje con texto localizado.
- Reset como texto secundario.
- Timestamp solo si difiere del estado global o está obsoleto.

#### Distribución responsiva

- Ancho objetivo inicial: aproximadamente 380–440 unidades lógicas.
- Por debajo del breakpoint basado en `gridUnit`, apilar anillo y ventanas.
- No fijar altura máxima igual a la altura implícita sin considerar la pantalla.
- Si el contenido excede el área disponible, usar scroll interno solo para el detalle, manteniendo cabecera y pie visibles cuando sea viable.
- Probar el popup cerca de los cuatro bordes de pantalla.

#### Pie

- Separador nativo.
- Acción Actualizar a la izquierda.
- Acción Configurar a la derecha.
- Usar botones/acciones nativos con estados hover, pressed, focus y disabled.
- Evitar un estilo “glass” propio; la translucidez debe venir del tema.

### 7.3 Página Proveedores

#### Restricción de shell

La página vive dentro del diálogo de Plasma. No se recrean la navegación lateral ni el pie.

#### Estructura

1. Encabezado de página.
2. Descripción breve.
3. Aviso de seguridad compacto y expandible.
4. Lista de filas de proveedor.
5. Intervalo de actualización.
6. Acción secundaria de volver a detectar/refrescar.

#### Fila de proveedor

Cada fila debe contener:

- icono o monograma;
- nombre;
- chip de autenticación: “API key”, “CLI local” o “servicio local”;
- estado: listo, falta configuración, no instalado, error;
- acción Editar cuando haya credencial;
- switch Habilitado.

La fila usa texto del tema; el color de marca se limita al icono o un pequeño fondo tintado.

#### Editor de credenciales

Al pulsar Editar:

- expandir un editor dentro de la fila;
- mantener la credencial oculta;
- permitir mostrar/ocultar;
- incluir texto específico del proveedor;
- usar Guardar de forma explícita;
- ofrecer Cancelar para descartar el borrador local;
- actualizar disponibilidad solo después de guardar;
- no guardar una credencial por simple pérdida de foco.

Para OpenCode, agrupar cookie y workspace ID en el mismo editor.

#### Semántica Aplicar/Cancelar

Antes de implementar el nuevo contenido, realizar un spike técnico corto:

1. Determinar qué cambios puede gestionar el sistema `cfg_*` de Plasma.
2. Mantener secretos fuera del archivo normal del plasmoide mientras no exista KWallet.
3. Decidir y documentar si:
   - los switches se aplican con el botón Aplicar del shell; y
   - las credenciales se guardan explícita e inmediatamente.
4. Si una acción es inmediata, indicarlo en la UI y permitir revertirla dentro del editor.

No se deben mover API keys al archivo ordinario de configuración solo para obtener semántica de Aplicar; se perdería la garantía actual de permisos `0600`.

También se deben retirar o explicar las entradas de API key presentes en `main.xml`, porque el backend actual lee `SecureSettings` y no esas propiedades.

### 7.4 Página Apariencia

#### Decisiones principales

Mostrar primero:

- fuente de color: Sistema / Marca / Paleta;
- densidad: Cómoda / Compacta;
- forma del panel: Anillo / Barra / Icono;
- mostrar porcentaje;
- mostrar icono;
- vista previa.

#### Opciones avanzadas

Mover a una sección expandible:

- ancho;
- grosor;
- tamaño de anillo;
- estilo de popup legado;
- ASCII;
- radio;
- bordes.

Ocultar controles que no afectan a la selección actual. Por ejemplo, el grosor de barra no se muestra si la forma es Icono.

#### Tema

La primera versión rediseñada solo ofrece:

- “Seguir Plasma”, siempre activo para fondos y texto.

No se añade Claro/Oscuro hasta que sea posible garantizar que contenido, controles y chrome del popup cambien como una unidad y mantengan alto contraste.

#### Acento

El mockup de círculos de color se adapta así:

- Sistema: `highlightColor`;
- Marca: un color por proveedor;
- Paleta: familia + variante.

La vista previa debe mostrar el componente real del panel y una miniatura del popup, no solo seis muestras.

#### Defaults y migración

- Los usuarios actuales conservan valores.
- Los nuevos usuarios reciben el nuevo preset curado.
- “Restablecer” restaura el nuevo preset.
- Las opciones legadas siguen funcionando durante al menos una versión estable.
- Después se evaluará, con telemetría voluntaria o feedback manual, qué estilos siguen justificando mantenimiento.

---

## 8. Arquitectura visual propuesta

### 8.1 Nuevos componentes QML

```text
contents/ui/
├── main.qml
├── components/
│   ├── PanelQuotaIndicator.qml
│   ├── PopupHeader.qml
│   ├── CriticalLimitSummary.qml
│   ├── ProviderSelector.qml
│   ├── ProviderSelectorButton.qml
│   ├── ProviderDetail.qml
│   ├── LimitRow.qml
│   ├── QuotaRing.qml
│   ├── StatusMessage.qml
│   └── PopupFooter.qml
├── config/
│   ├── Config.qml
│   ├── ConfigAppearance.qml
│   ├── ProviderSettingsRow.qml
│   ├── CredentialEditor.qml
│   └── AppearancePreview.qml
├── UiTokens.qml
├── UsageUiModel.js
└── legacy/
    ├── AsciiMeter.qml
    └── otros estilos que se conserven temporalmente
```

No es obligatorio mover todos los archivos en el primer commit. La extracción debe ocurrir por comportamiento entregable, no por tipo de archivo.

### 8.2 Responsabilidades

#### `UiTokens.qml`

Centraliza:

- spacing derivado de Kirigami;
- tamaños mínimos de icono;
- breakpoints derivados de `gridUnit`;
- radios discretos;
- duración de animaciones;
- opacidades permitidas;
- helpers de color con contraste.

No contiene una paleta clara u oscura completa.

#### `UsageUiModel.js`

Funciones puras:

- `validLimits(provider)`;
- `tightestLimit(provider)`;
- `globalTightest(enabledProviders)`;
- `freshness(enabledProviders, now)`;
- `providerHealth(provider)`;
- `safeSelectedProvider(enabledProviders, configuredName)`;
- formateo de edad y porcentaje, dejando las frases traducibles en QML.

Estas funciones deben tener pruebas.

#### `ProviderDetail.qml`

Solo presenta datos. No llama directamente a red, disco o settings.

Entradas:

- provider;
- accent;
- dense;
- showResets;
- refreshing.

#### `main.qml`

Conserva:

- ciclo de refresco;
- conexión con registro;
- representación compacta/full;
- selección;
- apertura de configuración.

Deja de contener toda la maquetación concreta del popup.

### 8.3 Flujo de datos

```mermaid
flowchart LR
    Providers[ProviderRegistry] --> Model[UsageUiModel]
    Config[Plasmoid.configuration] --> Model
    Model --> Summary[Resumen global]
    Model --> Selector[Selector de proveedor]
    Model --> Detail[Detalle seleccionado]
    Model --> Panel[Indicador del panel]
    Theme[Kirigami.Theme + Plasma Units] --> Summary
    Theme --> Selector
    Theme --> Detail
    Theme --> Panel
```

La capa de tema nunca modifica datos. La capa de datos nunca decide colores hexadecimales.

---

## 9. Instrucciones de implementación por fase

Cada fase está diseñada como una unidad revisable. Pruebas y documentación viajan en el mismo commit que el comportamiento.

### Fase 0 — Congelar comportamiento y preparar pruebas visuales

#### Objetivo

Poder rediseñar sin romper refresco, selección, caché, tooltips o configuración.

#### Trabajo

1. Documentar estados de fixture:
   - proveedor activo con dos límites;
   - activo con un límite;
   - cargando sin caché;
   - cargando con caché;
   - error con caché;
   - error sin datos;
   - no disponible;
   - cero proveedores.
2. Añadir un modo de datos de prueba solo para desarrollo, o componentes QML instanciables con datos fake.
3. Añadir pruebas para la lógica de “más ajustado”.
4. Definir la matriz de capturas de referencia.
5. Registrar medidas actuales del popup con 1, 3 y 6 proveedores.

#### Validación

- Tests actuales siguen verdes.
- El modo de fixtures no entra en el paquete de producción o está protegido por una opción de build.

#### Commit sugerido

`test(ui): add quota states and aggregate summary fixtures`

### Fase 1 — Tokens adaptativos y contrato de tema

#### Objetivo

Crear una base visual independiente de Breeze, Liquid Glass o cualquier tema concreto.

#### Trabajo

1. Crear `UiTokens.qml`.
2. Sustituir spacing repetido en nuevos componentes por unidades Kirigami.
3. Definir roles de superficie, texto, borde, selección, error y marca.
4. Implementar un helper de contraste para decidir si el color de marca puede usarse como foreground.
5. Mantener el fondo raíz del popup transparente.
6. Evitar sombras propias en la primera iteración.
7. Establecer duraciones:
   - progreso: aproximadamente 180–250 ms;
   - cambios de selección: aproximadamente 120–180 ms;
   - respetar configuración de animaciones reducidas si Plasma/Qt la expone.

#### Validación

- Breeze claro/oscuro.
- Un tema translúcido.
- Un tema opaco.
- Alto contraste.
- Acentos del sistema muy claros y muy oscuros.

#### Commit sugerido

`feat(ui): add Plasma-adaptive visual tokens and color roles`

### Fase 2 — Indicador moderno del panel

#### Objetivo

Entregar valor visual visible sin depender todavía del popup nuevo.

#### Trabajo

1. Crear `PanelQuotaIndicator.qml`.
2. Calcular el límite más ajustado del proveedor seleccionado.
3. Integrar porcentaje dentro del anillo cuando haya espacio.
4. Añadir variantes adaptativas por orientación/espacio.
5. Persistir selección válida.
6. Conservar tooltip y clic medio.
7. Representar:
   - loading;
   - error;
   - stale;
   - sin datos.
8. Mantener Barra e Icono como alternativas configurables.
9. Tratar estilos ASCII como legado avanzado.

#### Validación

- Panel horizontal de 24, 32, 40, 48 y 64 unidades.
- Panel vertical.
- Escala 100 %, 125 %, 150 % y 200 %.
- Texto grande.
- Nombres largos en tooltip.

#### Commit sugerido

`feat(panel): add adaptive provider quota indicator`

### Fase 3 — Resumen y salud agregada del popup

#### Objetivo

Responder al abrir: qué límite está más ajustado y cuán frescos son los datos.

#### Trabajo

1. Crear `UsageUiModel.js`.
2. Crear `PopupHeader.qml`.
3. Crear `CriticalLimitSummary.qml`.
4. Definir freshness:
   - “ahora”;
   - minutos;
   - obsoleto;
   - actualización parcial.
5. Excluir límites inválidos y proveedores sin datos del mínimo.
6. No ocultar errores parciales.
7. Añadir acción nativa de refresco.
8. Mantener el último valor durante la actualización.

#### Posible extensión mínima de backend

Si los estados individuales no bastan para saber cuándo termina `refreshAll()`:

- exponer en `ProviderRegistry` un contador/estado agregado;
- emitir inicio y fin de un ciclo;
- evitar inferirlo con timers visuales.

#### Validación

- Todos los casos de empate.
- Porcentajes 0, 1, 15, 40, 99 y 100.
- Un proveedor con error y otros correctos.
- Timestamps diferentes.
- Lista vacía.

#### Commit sugerido

`feat(popup): surface tightest quota and sync health`

### Fase 4 — Selector y detalle de un proveedor

#### Objetivo

Reemplazar el muro de tarjetas por navegación compacta.

#### Trabajo

1. Crear selector accesible y desplazable.
2. Crear `ProviderDetail.qml`.
3. Crear `LimitRow.qml`.
4. Reutilizar/refactorizar `CircleMeter` y `CapsuleBar`.
5. Hacer que el anillo muestre el mínimo del proveedor seleccionado.
6. Mostrar todas las ventanas en filas.
7. Añadir estados vacíos y de error dentro del detalle.
8. Adaptar layout por breakpoint.
9. Conservar selección al refrescar.
10. Eliminar el borde fuerte de tarjeta seleccionada del flujo principal.

#### Migración de layouts actuales

- Nuevo layout: `overview`, predeterminado en instalaciones nuevas.
- `cards`, `dense`, `list`, `circles` y `ascii`: disponibles en Avanzado durante transición.
- No borrar componentes legados hasta confirmar que el nuevo popup cubre casos de uso.

#### Validación

- 1, 2, 3 y 6 proveedores.
- Teclado: Tab, Shift+Tab, flechas, Enter/Espacio.
- Cambio de proveedor mientras refresca.
- Proveedor deshabilitado desde configuración con popup abierto.
- Resets largos y localizados.

#### Commit sugerido

`feat(popup): add provider tabs and focused quota detail`

### Fase 5 — Pie nativo y estados de recuperación

#### Objetivo

Completar el popup sin controles dependientes de un estilo visual particular.

#### Trabajo

1. Sustituir `GlassButton` por controles/acciones nativos.
2. Añadir separador.
3. Deshabilitar refresco duplicado si existe ciclo activo.
4. Mostrar mensaje accionable cuando no hay proveedores.
5. Abrir configuración en la categoría apropiada si la API lo permite.
6. Añadir `Accessible.name`, `Accessible.description` y tooltips.
7. Revisar cursor, hover, pressed, focus y disabled.

#### Commit sugerido

`feat(popup): use native actions and recovery states`

### Fase 6 — Rediseño de Proveedores

#### Objetivo

Convertir el formulario largo en una lista escaneable sin reemplazar el shell KDE.

#### Trabajo

1. Crear `ProviderSettingsRow.qml`.
2. Crear `CredentialEditor.qml`.
3. Mostrar método de autenticación como chip.
4. Usar un switch para habilitación.
5. Añadir acción Editar solo donde aplica.
6. Guardar credenciales con acción explícita.
7. Integrar disponibilidad y setup en una sola línea.
8. Mantener el ScrollView y altura implícita correctos.
9. Resolver/documentar la semántica Aplicar/Cancelar.
10. Reducir avisos iniciales y usar mensajes contextuales.

#### Seguridad

- No registrar credenciales.
- No incluir valores reales en tests o screenshots.
- Mantener permisos `0600`.
- No copiar secretos al portapapeles automáticamente.
- No revelar la credencial por defecto.

#### Commit sugerido

`feat(config): redesign provider setup as secure status rows`

### Fase 7 — Rediseño de Apariencia y preview real

#### Objetivo

Hacer que la personalización sea comprensible y predecible.

#### Trabajo

1. Separar decisiones principales y avanzadas.
2. Añadir selector de densidad.
3. Simplificar forma a Anillo/Barra/Icono en el bloque principal.
4. Mantener “Seguir Plasma” como contrato de tema.
5. Reorganizar Sistema/Marca/Paleta.
6. Crear `AppearancePreview.qml` con el componente real.
7. Ocultar controles irrelevantes.
8. Unificar fuente de datos de paletas.
9. Actualizar defaults en `main.xml` y en cualquier helper.
10. Implementar migración que no sobrescriba preferencias existentes.
11. Mantener reset único y claro.

#### Commit sugerido

`feat(config): simplify appearance choices with live preview`

### Fase 8 — Localización, accesibilidad y documentación

#### Objetivo

Cerrar calidad de producto antes de cambiar el default.

#### Trabajo

1. Extraer todas las cadenas.
2. Crear/completar catálogo español.
3. Revisar inglés.
4. Usar plurales para número de proveedores.
5. Evitar concatenaciones no traducibles.
6. Revisar lectura con lector de pantalla.
7. Verificar orden de foco.
8. Añadir capturas claro/oscuro al README.
9. Actualizar referencia de configuración.
10. Documentar estilos legados y migración.
11. Registrar el cambio en CHANGELOG.

#### Commit sugerido

`feat(ui): ship localized accessible overview experience`

### Fase 9 opcional — Historial real

#### No bloquear el rediseño principal con esta fase

Antes de dibujar un gráfico hay que responder:

- ¿Qué mide exactamente: porcentaje restante, consumo, tokens o costo?
- ¿Es comparable entre proveedores?
- ¿Cómo se representa un reset?
- ¿Qué precisión y retención son necesarias?
- ¿Qué proveedores entregan tokens/costo real?

#### Recomendación

Primera versión posible:

- guardar snapshots de porcentaje restante;
- etiquetar el gráfico “Historial de cuota restante”;
- marcar resets como discontinuidades;
- almacenar solo datos no sensibles;
- reducir resolución con el tiempo;
- permitir borrar/desactivar historial;
- no afirmar tokens o costo si no vienen del proveedor.

Un gráfico de “8.2M tokens · $61.40” solo se implementará cuando el backend disponga de esos valores con una unidad y procedencia verificables.

#### Commit/PR sugerido

`feat(history): persist and chart privacy-safe quota snapshots`

Debe ser un PR independiente.

---

## 10. Cambios de configuración previstos

### Nuevas claves no sensibles

Propuesta inicial:

```xml
selected_provider
appearance_preset_version
ui_density
compact_style
compact_show_icon
compact_show_percent
expanded_style
color_mode
```

### Reutilización

- `refresh_interval`.
- `compact_width`, solo en modo avanzado.
- `compact_bar_height`.
- `compact_circle_size`.
- `expanded_show_resets`.
- `expanded_width`.
- `palette_family`.
- `palette_variant`.

### Legado

- `expanded_dense` se migra a `ui_density`.
- `use_brand_colors` ya está sustituido conceptualmente por `color_mode`.
- `show_border` y `card_radius` pasan a Avanzado o quedan sin efecto en componentes nativos.
- `ascii_width` se conserva mientras exista el modo legado.

### Regla de migración

Nunca determinar “usuario nuevo” solo por el valor de una opción, porque un usuario puede haber elegido justamente el default anterior. Usar `appearance_preset_version`:

```text
sin clave
├── instalación existente detectada por otras claves → conservar y marcar versión
└── instalación realmente nueva → aplicar preset moderno

versión anterior
└── migrar solo equivalencias seguras
```

---

## 11. Pruebas y control de calidad

### 11.1 Automatizadas

#### Mantener

- `appstreamtest`.
- `parser_tests`.

#### Añadir

- Tests de funciones agregadas:
  - mínimo global;
  - mínimo por proveedor;
  - selección válida;
  - freshness;
  - listas vacías;
  - límites inválidos.
- Qt Quick Tests para:
  - cambios de selector;
  - visibilidad por estado;
  - layout compacto/amplio;
  - accesibilidad básica.
- `qmllint` para nuevos componentes, cuando esté disponible.
- Validación de que todas las claves de default coinciden entre XML y UI.

### 11.2 Matriz visual

| Dimensión | Casos |
|---|---|
| Tema Plasma | Breeze claro, Breeze oscuro, translúcido, opaco, alto contraste |
| Acento | azul, claro, oscuro, saturado, monocromo |
| Escala | 100 %, 125 %, 150 %, 200 % |
| Fuente | normal, grande, muy grande |
| Panel | superior, inferior, izquierdo, derecho |
| Altura panel | pequeña, normal, grande |
| Proveedores | 0, 1, 3, 6 |
| Datos | loading, active, stale, partial error, total error, unavailable |
| Porcentaje | 0, 1, 15, 40, 53, 99, 100 |
| Idioma | español, inglés, pseudo-localización |
| Pantalla | popup cerca de cada borde y en monitor secundario |

### 11.3 Herramientas de validación

- `plasmoidviewer` para representación flotante y escenarios de desarrollo.
- Instalación local con el script del repositorio.
- Reinicio controlado del plasmoide, evitando reiniciar Plasma como primer recurso.
- Capturas comparables con el mismo set de fixtures.

La documentación oficial de Plasma muestra `plasmoidviewer -a package --location=floating --formfactor=planar` como base para probar un widget flotante.

### 11.4 Criterios de aceptación globales

- El popup responde en menos de un vistazo cuál es el límite más ajustado.
- No hay scroll con tres proveedores en una pantalla normal, salvo fuentes/escala grandes.
- Se puede llegar a todas las acciones por teclado.
- Ningún texto esencial depende del color de marca.
- No hay fondos claros u oscuros fijados por código.
- El popup conserva el fondo/chrome del tema Plasma.
- El panel funciona horizontal y verticalmente.
- Las opciones actuales no se pierden al actualizar.
- No se muestran datos inventados del mockup.
- No se degrada el almacenamiento seguro actual.
- Tests C++ y QML quedan verdes.

---

## 12. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| El selector no cabe con seis proveedores | Alto | Lista horizontal desplazable y botones compactos. |
| Colores de marca sin contraste | Alto | Texto del tema y marca limitada a indicadores. |
| Popup demasiado alto con fuentes grandes | Alto | Layout responsivo y scroll interno acotado. |
| Tema custom rompe superficies alfa | Alto | Roles semánticos y pruebas en varios temas. |
| Cancelar no revierte ajustes inmediatos | Alto | Spike de configuración, edición con borrador y guardado explícito. |
| Defaults nuevos pisan preferencias | Alto | Versionar preset y migrar conservadoramente. |
| Refresco agregado reporta éxito falso | Medio | Estado global real o timestamp conservador. |
| Tendencia visualiza una métrica engañosa | Alto | Posponer y definir contrato antes de almacenar. |
| Demasiados estilos duplican mantenimiento | Medio | Experiencia principal + sección legado durante transición. |
| Refactor QML rompe Plasma 6.0 | Alto | Evitar APIs no disponibles, probar mínimo soportado o elevarlo explícitamente. |
| Iconos raster “dark” fallan en fondo claro | Medio | Auditar assets y preferir SVG adaptable/variantes apropiadas. |

---

## 13. Orden de entrega recomendado

### Milestone A — Fundaciones

- Fase 0.
- Fase 1.
- Fase 2.

Resultado visible: panel más moderno y adaptativo sin cambiar aún todo el popup.

### Milestone B — Nuevo popup

- Fase 3.
- Fase 4.
- Fase 5.

Resultado visible: experiencia de resumen + detalle lista para uso diario.

### Milestone C — Configuración

- Fase 6.
- Fase 7.

Resultado visible: preferencias más claras dentro del shell nativo de KDE.

### Milestone D — Calidad y default

- Fase 8.
- Activar `overview` como default para instalaciones nuevas.
- Mantener estilos legados temporalmente.

### Milestone E — Datos históricos, opcional

- Fase 9 como iniciativa independiente.

---

## 14. Estimación orientativa

La estimación depende de cuánto se automatice la prueba QML y de si la semántica Aplicar/Cancelar requiere backend adicional.

| Bloque | Esfuerzo aproximado | Complejidad |
|---|---:|---|
| Fixtures, modelo agregado y tokens | 2–3 días | media |
| Indicador del panel | 2–3 días | media-alta |
| Popup nuevo | 4–6 días | alta |
| Proveedores en configuración | 3–5 días | alta por credenciales/semántica |
| Apariencia y preview | 3–4 días | media-alta |
| Accesibilidad, i18n, matriz visual | 3–5 días | alta por amplitud |
| Historial opcional | 5–10+ días | alta y dependiente de datos |

Total recomendado para el rediseño principal, sin historial: **17–26 días de trabajo enfocado**, repartidos en unidades pequeñas y revisables. No conviene comprimirlo en un solo cambio porque el popup, panel y configuración tienen riesgos y ciclos de validación distintos.

---

## 15. Definición de terminado por componente

### Panel

- Adaptativo.
- Tooltip completo.
- Selección persistente.
- Estados visibles.
- Pruebas horizontal/vertical.

### Popup

- Resumen global correcto.
- Selector accesible.
- Detalle de un proveedor.
- Acciones nativas.
- Estado vacío/error.
- Tema claro/oscuro/custom validado.

### Proveedores

- Filas escaneables.
- Autenticación y disponibilidad claras.
- Credencial editada explícitamente.
- Seguridad preservada.
- Semántica de guardado documentada.

### Apariencia

- Opciones principales comprensibles.
- Avanzado condicional.
- Preview real.
- Defaults versionados.
- Sin forzar un tema incompatible con Plasma.

---

## 16. Referencias oficiales para la implementación

- [KDE Plasma Widget — setup y representaciones](https://develop.kde.org/docs/plasma/widget/setup/)
- [KDE Plasma Widget — ejemplos y tamaño configurable](https://develop.kde.org/docs/plasma/widget/examples/)
- [KDE Plasma Widget — pruebas](https://develop.kde.org/docs/plasma/widget/testing/)
- [Kirigami — colores y temas](https://develop.kde.org/docs/getting-started/kirigami/style-colors/)
- [Kirigami — FormLayout y secciones](https://develop.kde.org/docs/getting-started/kirigami/components-formlayouts/)

Estas referencias respaldan cuatro decisiones centrales del plan:

1. mantener `PlasmoidItem` con representaciones compacta y completa;
2. probar tamaño/form factor con herramientas Plasma;
3. usar colores semánticos de Kirigami en vez de valores fijos;
4. estructurar formularios de configuración con componentes y secciones nativas.

---

## 17. Decisión final recomendada

Implementar primero el **popup de resumen + proveedor seleccionado**, acompañado por el **indicador adaptativo del panel**. Es el cambio con mayor impacto en percepción y uso diario.

Después rediseñar las páginas de configuración sin intentar reemplazar el diálogo nativo de Plasma. Allí el objetivo no es “hacer una app web dentro de KDE”, sino conseguir que la utilidad se sienta intencional, clara y actual dentro de cualquier escritorio Plasma:

- Breeze claro u oscuro;
- un tema translúcido;
- un tema opaco;
- un esquema de alto contraste;
- diferentes tamaños de panel y pantalla.

La referencia visual es buena en jerarquía, pero la implementación correcta para KDE será menos literal y más robusta: el producto aporta estructura, identidad y datos; Plasma aporta el entorno visual.
