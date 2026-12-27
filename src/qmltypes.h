#pragma once

/// Registers Provider, ProviderRegistry and UpdateManager under `uri` 1.0. Shared by the Plasma
/// QML plugin (src/plugin.cpp) and the Windows tray app (windows/src/main.cpp).
void registerAiusageQmlTypes(const char *uri);
