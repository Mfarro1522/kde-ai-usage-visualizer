#pragma once

/// Breeze look on Windows: palette, fonts and icon theme for the whole app.
namespace Theme {

/// Apply Breeze Light or Dark according to the Windows app mode, and keep
/// following it while the app runs. Call once, after creating QApplication.
void install();

/// True when the taskbar (not the apps) uses the light theme. Windows lets the
/// user choose the two separately.
bool taskbarIsLight();

} // namespace Theme
