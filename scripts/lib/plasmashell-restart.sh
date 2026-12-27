#!/usr/bin/env bash
# Shared plasmashell restart + QML import-path plumbing (ARQ-04c).
#
# Single source of truth for the logic that install.sh and install-update.sh
# had each duplicated (and already diverging). Also shipped inside the release
# package for the curl installer (install.sh in the repository root). Source it:
#
#   source "$(dirname "${BASH_SOURCE[0]}")/lib/plasmashell-restart.sh"
#
# Exports:
#   is_graphical_session            — true when a display session is available.
#   write_session_env               — QML import path for future logins.
#   write_qml_dropin <qml_base>     — write the systemd user drop-in (idempotent).
#   restart_plasmashell_with_qml <qml_base>
#                                   — write drop-in (if any) + bounce plasmashell
#                                     so the new QML/C++ plugin loads.

is_graphical_session() {
  [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]
}

write_session_env() {
  # Plasma finds plasmoids under ~/.local/share automatically. The QML module
  # under ~/.local/lib/qt6/qml needs an import path for the session — both
  # ~/.config/environment.d/ (sourced by plasma-session) and
  # ~/.config/plasma-workspace/env/ (sourced by startplasma-*) are written so
  # either entry point works. The systemd drop-in for plasmashell.service
  # is created separately, below, when we restart it.
  mkdir -p "${HOME}/.config/environment.d" "${HOME}/.config/plasma-workspace/env"
  cat > "${HOME}/.config/environment.d/qml-aiusage.conf" <<EOF
QML_IMPORT_PATH=\${HOME}/.local/lib/qt6/qml:\${HOME}/.local/lib64/qt6/qml
QML2_IMPORT_PATH=\${HOME}/.local/lib/qt6/qml:\${HOME}/.local/lib64/qt6/qml
EOF
  chmod 600 "${HOME}/.config/environment.d/qml-aiusage.conf"
  cat > "${HOME}/.config/plasma-workspace/env/qml-aiusage.sh" <<'EOF'
#!/bin/sh
for d in "${HOME}/.local/lib/qt6/qml" "${HOME}/.local/lib64/qt6/qml"; do
  if [ -d "$d" ]; then
    export QML_IMPORT_PATH="${d}${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"
    export QML2_IMPORT_PATH="${d}${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
  fi
done
EOF
  chmod 700 "${HOME}/.config/plasma-workspace/env/qml-aiusage.sh"
  echo "==> Wrote QML import path helpers for user session"
}

# Write the systemd user override that makes QML_IMPORT_PATH visible to
# plasma-plasmashell.service. Safe to call with an empty argument (no-op).
write_qml_dropin() {
  local qml_base="${1:-}"
  [[ -z "$qml_base" ]] && return 0

  local dropin_dir="${HOME}/.config/systemd/user/plasma-plasmashell.service.d"
  local dropin_file="${dropin_dir}/qml-import-path.conf"
  mkdir -p "$dropin_dir"
  cat > "$dropin_file" <<EOF
[Service]
Environment="QML_IMPORT_PATH=${qml_base}"
Environment="QML2_IMPORT_PATH=${qml_base}"
EOF
  echo "==> Wrote systemd user drop-in: $dropin_file"
}

# Start a process detached from the current terminal so closing it doesn't
# SIGHUP the restarted shell (used by the no-systemd fallback).
_start_detached() {
  if command -v setsid >/dev/null 2>&1; then
    nohup setsid "$@" </dev/null >/dev/null 2>&1 &
  else
    nohup "$@" </dev/null >/dev/null 2>&1 &
  fi
  disown $! 2>/dev/null || true
}

# Replace an unmanaged plasmashell process (one started by startplasma rather
# than owned by plasma-plasmashell.service) so a later `systemctl restart`
# actually picks up the new QML plugin instead of leaving the old one in RAM.
_replace_unmanaged_plasmashell() {
  local old_pid
  old_pid="$(pgrep -xo plasmashell 2>/dev/null || true)"
  echo "==> Replacing unmanaged plasmashell process${old_pid:+ (PID ${old_pid})}"
  if command -v kquitapp6 >/dev/null 2>&1; then
    kquitapp6 plasmashell >/dev/null 2>&1 || true
  else
    killall plasmashell 2>/dev/null || true
  fi
  local _=
  for _ in {1..50}; do
    pgrep -x plasmashell >/dev/null 2>&1 || break
    sleep 0.1
  done
  # A hung shell must not keep ownership of org.kde.plasmashell; the user
  # explicitly requested a restart by running the installer.
  if pgrep -x plasmashell >/dev/null 2>&1; then
    killall plasmashell 2>/dev/null || true
    sleep 0.3
  fi
}

# Write the QML drop-in (if a user qml_base is given) then restart plasmashell
# so the new plugin loads. Best-effort: prints clear guidance when systemd is
# unavailable or the service unit is absent.
restart_plasmashell_with_qml() {
  local qml_base="${1:-}"

  if [[ -z "$qml_base" ]]; then
    echo "==> (no user QML path under ~/.local — nothing to restart)"
    return 0
  fi

  if ! is_graphical_session; then
    echo "==> (no graphical session detected — restart Plasma after you log in)"
    return 0
  fi

  write_qml_dropin "$qml_base"

  if ! command -v systemctl >/dev/null 2>&1; then
    echo "==> (no systemctl — restarting plasmashell detached)"
    killall plasmashell 2>/dev/null || true
    sleep 0.3
    _start_detached plasmashell --replace
    return 0
  fi

  if ! systemctl --user cat plasma-plasmashell.service >/dev/null 2>&1; then
    echo "==> (plasma-plasmashell.service not present — restarting plasmashell detached)"
    killall plasmashell 2>/dev/null || true
    sleep 0.3
    _start_detached plasmashell --replace
    return 0
  fi

  echo "==> Restarting plasma-plasmashell.service"
  systemctl --user daemon-reload 2>/dev/null || true

  # Some Plasma sessions start plasmashell directly from startplasma instead
  # of making it the MainPID of plasma-plasmashell.service. Restarting an
  # inactive Type=dbus unit then exits successfully without replacing that
  # already-running process, leaving old QML and C++ plugins in memory.
  if ! systemctl --user is-active --quiet plasma-plasmashell.service \
     && pgrep -x plasmashell >/dev/null 2>&1; then
    _replace_unmanaged_plasmashell
  fi

  if ! systemctl --user restart plasma-plasmashell.service; then
    echo "==> systemd restart failed — try logging out and back in" >&2
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null || true
    return 1
  fi

  local new_pid
  new_pid="$(systemctl --user show plasma-plasmashell.service \
             --property=MainPID --value 2>/dev/null || true)"
  if [[ -z "$new_pid" || "$new_pid" == "0" ]] || ! kill -0 "$new_pid" 2>/dev/null; then
    echo "==> plasmashell service reported success but has no live MainPID" >&2
    return 1
  fi
  echo "==> plasmashell restarted successfully (PID ${new_pid})"
  return 0
}
