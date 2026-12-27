# Versión para Windows

Icono en la bandeja del sistema que muestra la cuota restante del proveedor elegido y, al
hacer clic, abre el mismo popup que el widget de KDE.

> ¿Vas a modificar código? Lee primero [AGENTS.md](../AGENTS.md): explica qué archivos comparte
> con Linux.

## Usar

En PowerShell, sin permisos de administrador:

```powershell
curl.exe -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.ps1 | Out-String | iex
```

Windows suele esconder los iconos nuevos detrás de la flecha `^`. Arrástralo a la barra para que
quede siempre visible; ninguna aplicación puede hacerlo por ti.

También puedes bajar el `.zip` de la página de versiones, descomprimirlo y ejecutar su
`install.ps1`.

| Acción | Resultado |
|---|---|
| Clic | Abre o cierra el popup |
| Clic central | Actualiza |
| Clic derecho | Actualizar, configurar, iniciar con Windows, salir |

**Actualizar:** cuando hay una versión nueva, el popup muestra el botón **Actualizar**. También está en
Configurar → Proveedores, al final. La app se cierra, se reemplaza y vuelve a abrirse sola. Si algo
falla, el detalle queda en `%LOCALAPPDATA%\aiusage\update.log`.

Para quitarla, ejecuta `uninstall.ps1` desde `%LOCALAPPDATA%\Programs\KDE AI Usage Visualizer`. Conserva tus ajustes y credenciales, salvo con `-Purge`.

## Dónde guarda las cosas

Todo en `%LOCALAPPDATA%\aiusage\`:

| Archivo | Contenido |
|---|---|
| `credentials\plasmoid.ini` | API keys y cookies **cifradas con DPAPI**: solo se leen con tu cuenta en este equipo |
| `settings.ini` | Apariencia |
| `cache\*.json` | Última lectura de cada proveedor |
| `update.log` | Salida de la última actualización |

"Iniciar con Windows" crea un valor en `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`.

## Compilar

Instala [MSYS2](https://www.msys2.org) (`winget install MSYS2.MSYS2`) y, en su terminal:

```bash
pacman -S mingw-w64-ucrt-x86_64-{gcc,cmake,ninja,qt6-base,qt6-declarative,qt6-svg,qt6-tools}
```

Si un espejo va lento, añade `--disable-download-timeout`. Después, en PowerShell:

```powershell
.\windows\scripts\build.ps1            # compila en build\ y corre los tests
.\windows\scripts\build.ps1 -Package   # además crea dist\windows y el .zip
.\windows\scripts\install.ps1          # instala lo que haya en dist\windows (no descarga nada)
```

Si la política de ejecución los bloquea, antepón `powershell -ExecutionPolicy Bypass -File`.

## Cómo está hecho

```
windows/
├─ src/
│  ├─ main.cpp          arranque e instancia única
│  ├─ app.cpp           une todo: motor QML, contexto, idioma, tema
│  ├─ trayicon.cpp      dibuja el icono y su menú
│  ├─ shell.cpp         posición del popup y esquinas redondeadas
│  ├─ theme.cpp         paleta Breeze clara u oscura según Windows
│  ├─ catalog.cpp       lee po/*.po y ofrece i18n() y tr()
│  ├─ widgetconfig.cpp  lee contents/config/main.xml; equivale a Plasmoid.configuration
│  └─ autostart.cpp     iniciar con Windows
├─ qml/                 Main, PopupWindow y SettingsWindow
├─ shim/org/kde/…       sustitutos mínimos de Kirigami y Plasma
├─ style/AiusageBreeze  botones, listas, interruptores… con aspecto Breeze
├─ icons/aiusage        iconos con los nombres que usa Breeze
└─ scripts/             build, install, uninstall
```

El QML, los iconos y las traducciones van dentro del `.exe` con las mismas rutas relativas que en
el repositorio. Los logos se copian a `resources\`, junto al ejecutable.

`main.cpp` queda fuera de la biblioteca `aiusage_windows` para que `tests/test_windows_app.cpp`
cargue exactamente la misma app.

## Diagnóstico

Ver los mensajes de la app (cierra antes la que esté abierta):

```powershell
$env:QT_FORCE_STDERR_LOGGING = 1
.\build\app\kde-ai-usage-visualizer.exe 2>&1 | Out-Host
```

Guardar capturas de las ventanas y de los estilos de icono para revisar un cambio visual. Usa
una configuración aparte, pero las CLIs devuelven tu cuota real:

```powershell
$env:AIUSAGE_GRAB_DIR = "$env:TEMP"
.\build\app\test_windows_app.exe
```

Ambos comandos necesitan `C:\msys64\ucrt64\bin` en el `PATH`.

## Limitaciones

- Windows 11 no permite widgets de terceros incrustados en la barra de tareas, así que no existe la
  barra ancha del panel de KDE. Las opciones de ancho, grosor y texto se ocultan en Ajustes.
- Los estilos ASCII del panel se muestran como barra.
- El ejecutable no está firmado: SmartScreen puede avisar la primera vez.
