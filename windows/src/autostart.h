#pragma once

/// "Start with Windows", stored in the per-user Run key. No admin rights needed.
namespace Autostart {
bool isEnabled();
void setEnabled(bool on);
} // namespace Autostart
