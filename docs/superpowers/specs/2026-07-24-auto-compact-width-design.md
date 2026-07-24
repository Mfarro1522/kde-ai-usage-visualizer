# Diseño: ancho automático del widget compacto

## Objetivo

Hacer que el ancho del widget compacto de KDE Plasma se adapte automáticamente al contenido visible y a cada estilo de indicador, manteniendo un modo manual opcional para quienes necesiten un ancho fijo.

## Comportamiento

- El modo automático estará activado por defecto.
- En modo automático, el ancho se calculará según el estilo seleccionado y los elementos visibles.
- En modo manual, `compact_width` seguirá controlando el ancho del widget.
- Cambiar de estilo recalculará el ancho automáticamente cuando el modo automático esté activo.
- El preview de configuración y el widget real deberán usar la misma lógica.

## Reglas por estilo

- **Ring/círculo:** diámetro del círculo más padding y, si está visible, el logo y su separación.
- **Barra:** ancho suficiente para mostrar la barra y los elementos visibles; el tamaño manual solo tendrá prioridad en modo manual.
- **Texto:** ancho del texto y del resto de elementos visibles.
- **Minimal:** ancho compacto según sus elementos visibles.
- **ASCII:** ancho basado en el número de celdas configuradas.
- **Logo solo o logo + indicador:** solo se contabilizan los elementos que realmente están visibles.

## Arquitectura

1. Añadir una configuración booleana `compact_auto_width`, activada por defecto.
2. Centralizar en `main.qml` la decisión entre ancho automático y manual.
3. Mantener reglas específicas por estilo dentro de `compactContentWidth()` o funciones auxiliares equivalentes.
4. Usar el `implicitWidth` de `PanelQuotaIndicator.qml` como respaldo del contenido real, sin permitir que el layout corte el indicador.
5. Aplicar `Layout.preferredWidth`, `minimumWidth` y `maximumWidth` de forma coherente con el modo seleccionado.
6. Pasar el mismo modo y valores efectivos al preview de apariencia.

## Límites y compatibilidad

- El ancho automático nunca será menor que el mínimo necesario para que el indicador sea visible.
- El modo manual conservará el comportamiento existente basado en `compact_width`.
- No se modificarán las dimensiones ni el comportamiento del popup expandido.
- No se eliminarán los tamaños configurables de icono, círculo, barra o ASCII.

## Verificación

Se verificará manualmente y, si la estructura disponible lo permite, mediante comprobaciones automatizadas de QML/configuración:

- Ring con y sin logo.
- Barra con distintos tamaños.
- Texto y minimal.
- ASCII con diferente número de celdas.
- Cambio de estilo en modo automático.
- Activación del modo manual y modificación de `compact_width`.
- Panel horizontal y vertical.
- Preview coincidente con el widget real.
