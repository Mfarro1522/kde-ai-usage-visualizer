#!/usr/bin/env bash
# KDE AI Usage Visualizer — quick installer and updater for Linux (Plasma 6).
#
#   curl -fsSL https://github.com/Mfarro1522/kde-ai-usage-visualizer/releases/latest/download/install.sh | bash
#
# Options (after `| bash -s --`):
#   --version X.Y.Z     install that release instead of the latest one
#   --from-source       compile instead of using the prebuilt package
#   --uninstall         remove the widget (settings and keys are kept)
#   --update            do nothing unless there is a newer release. This is what the
#                       Update button of the widget runs, from the copy that the
#                       installer leaves in ~/.local/share/aiusage/updater/
#
# Everything goes under $HOME; root is never needed. This file is standalone on
# purpose: it must work without a checkout. To build from a checkout, use
# scripts/install.sh.
set -euo pipefail

REPO="Mfarro1522/kde-ai-usage-visualizer"
RELEASES="${AIUSAGE_RELEASES_URL:-https://github.com/${REPO}/releases}" # overridden by tests
ID="io.github.mfarro1522.aiusage"
QML_REL="io/github/mfarro1522/aiusage"

PREFIX="${HOME}/.local"
PLASMOID="${PREFIX}/share/plasma/plasmoids/${ID}"
UPDATER="${PREFIX}/share/aiusage/updater"

TMP=""
cleanup() { if [[ -n "$TMP" ]]; then rm -rf "$TMP"; fi; }

say()  { printf '==> %s\n' "$*"; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

fetch() { # url, output file
  local proto=(--proto '=https' --tlsv1.2)
  [[ -n "${AIUSAGE_RELEASES_URL:-}" ]] && proto=()
  curl "${proto[@]}" -fsSL --retry 3 --connect-timeout 15 -o "$2" "$1"
}

latest_version() {
  # /releases/latest redirects to /releases/tag/vX.Y.Z. Unlike the REST API it
  # has no hourly limit per IP address.
  local url
  url="$(curl -fsSLI --retry 3 --connect-timeout 15 -o /dev/null -w '%{url_effective}' "${RELEASES}/latest")" \
    || die "cannot reach ${RELEASES}"
  [[ "$url" =~ /tag/v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || die "no published release found at ${RELEASES}"
  echo "${BASH_REMATCH[1]}"
}

installed_version() {
  sed -n 's/.*"Version": *"\([0-9.]*\)".*/\1/p' "${PLASMOID}/metadata.json" 2>/dev/null | head -n1
}

is_newer() { # is $1 newer than $2?
  [[ "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n1)" == "$1" ]]
}

# Download and verify release $1; echoes the unpacked directory. Returns 1 when
# there is no usable package and 2 when it was tampered with or corrupted.
download() {
  local version="$1" asset="kde-ai-usage-visualizer-linux-$(uname -m).tar.gz"
  fetch "${RELEASES}/download/v${version}/SHA256SUMS" "${TMP}/SHA256SUMS" || return 1
  if ! grep -q "  ${asset}\$" "${TMP}/SHA256SUMS"; then
    echo "no prebuilt package for $(uname -m)" >&2
    return 1
  fi
  fetch "${RELEASES}/download/v${version}/${asset}" "${TMP}/${asset}" || return 1
  (cd "$TMP" && grep "  ${asset}\$" SHA256SUMS | sha256sum -c --quiet -) >&2 || return 2
  mkdir -p "${TMP}/package"
  tar -xzf "${TMP}/${asset}" -C "${TMP}/package" || return 1
  echo "${TMP}/package"
}

# The plugin is C++ and links against the distro's Qt. A release built with a
# newer Qt than the installed one would leave the widget unable to load.
is_compatible() { # package dir
  local plugin="$1/lib/qt6/qml/${QML_REL}/libaiusage_qmlplugin.so" out
  out="$(ldd -r "$plugin" 2>&1)" || return 1
  ! grep -qE 'not found|undefined symbol' <<<"$out"
}

# Replace directory $2 with $1 through renames. plasmashell may have the old
# plugin mapped: writing over the same file would crash it.
swap_dir() {
  mkdir -p "$(dirname "$2")"
  rm -rf "$2.new" "$2.old"
  cp -r "$1" "$2.new"
  if [[ -e "$2" ]]; then mv "$2" "$2.old"; fi
  mv "$2.new" "$2"
  rm -rf "$2.old"
}

install_tree() { # package dir
  local pkg="$1"
  swap_dir "${pkg}/lib/qt6/qml/${QML_REL}" "${PREFIX}/lib/qt6/qml/${QML_REL}"
  # A copy built from source on a lib64 distro would shadow nothing but confuse.
  rm -rf "${PREFIX}/lib64/qt6/qml/${QML_REL}"
  swap_dir "${pkg}/share/plasma/plasmoids/${ID}" "$PLASMOID"
  local extra
  for extra in icons metainfo locale; do
    if [[ -d "${pkg}/share/${extra}" ]]; then
      mkdir -p "${PREFIX}/share/${extra}"
      cp -r "${pkg}/share/${extra}/." "${PREFIX}/share/${extra}/"
    fi
  done
  # The updater is this very script, so rename instead of writing over it.
  mkdir -p "$UPDATER"
  cp "${pkg}/install.sh" "${UPDATER}/install.sh.new"
  chmod 755 "${UPDATER}/install.sh.new"
  mv "${UPDATER}/install.sh.new" "${UPDATER}/install.sh"
  if command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 >/dev/null 2>&1 || true
  fi
}

from_source() { # version
  command -v git >/dev/null 2>&1 || die "git is required to build from source"
  say "Building v$1 from source"
  git clone --quiet --depth 1 --branch "v$1" "https://github.com/${REPO}.git" "${TMP}/source"
  "${TMP}/source/scripts/install.sh" --user </dev/null
  # The Update button needs a prebuilt package; without this it links to the
  # releases page instead.
  rm -rf "$UPDATER"
}

cmd_install() {
  local version="$1" source_build="$2" update="$3" pkg="" rc=0 current
  command -v plasmashell >/dev/null 2>&1 || die "KDE Plasma not found (plasmashell is missing)"
  # Without a display (SSH, a TTY) plasmashell cannot even print its version, so
  # only a version that is known to be too old is an error.
  if [[ "$(plasmashell --version 2>/dev/null || true)" =~ [[:space:]]([0-9]+)\. ]]; then
    [[ "${BASH_REMATCH[1]}" -ge 6 ]] || die "KDE Plasma 6 is required (found ${BASH_REMATCH[1]})"
  fi

  [[ -n "$version" ]] || version="$(latest_version)"
  if [[ "$update" -eq 1 ]]; then
    current="$(installed_version)"
    if [[ -n "$current" ]] && ! is_newer "$version" "$current"; then
      say "v${current} is the latest version"
      return 0
    fi
  fi
  if [[ "$source_build" -eq 0 ]]; then
    say "Downloading v${version}"
    pkg="$(download "$version")" || rc=$?
    # Never hide a bad checksum behind a source build.
    [[ "$rc" -ne 2 ]] || die "checksum mismatch; nothing was installed"
    if [[ "$rc" -ne 0 ]]; then
      pkg=""
    elif ! is_compatible "$pkg"; then
      say "The prebuilt package does not match this system's Qt"
      pkg=""
    fi
  fi
  if [[ -z "$pkg" ]]; then
    # Compiling for minutes behind a button press would look like a hang.
    [[ "$update" -eq 0 ]] || die "no package of v${version} for this system; run the install command to build it"
    from_source "$version"
    return 0
  fi

  install_tree "$pkg"
  # shellcheck source=scripts/lib/plasmashell-restart.sh
  source "${pkg}/scripts/lib/plasmashell-restart.sh"
  write_session_env
  write_qml_dropin "${PREFIX}/lib/qt6/qml"
  restart_plasmashell_with_qml "${PREFIX}/lib/qt6/qml" || true

  say "Installed v${version}"
  echo "    Right-click the panel → Add Widgets → search \"AI Usage\" / \"Uso de IA\""
}

cmd_uninstall() {
  rm -rf "$PLASMOID" "${PREFIX}/lib/qt6/qml/${QML_REL}" "${PREFIX}/lib64/qt6/qml/${QML_REL}" "$UPDATER"
  rm -f "${HOME}/.config/environment.d/qml-aiusage.conf" \
        "${HOME}/.config/plasma-workspace/env/qml-aiusage.sh" \
        "${HOME}/.config/systemd/user/plasma-plasmashell.service.d/qml-import-path.conf"
  say "Uninstalled. Your keys are still in ~/.config/aiusage/"
}

main() {
  local action=install version="" source_build=0 update=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --version) [[ $# -ge 2 ]] || die "--version needs a value"; version="${2#v}"; shift ;;
      --from-source) source_build=1 ;;
      --update) update=1 ;;
      --uninstall) action=uninstall ;;
      *) die "unknown option: $1" ;;
    esac
    shift
  done
  [[ "$(uname -s)" == Linux ]] || die "this installer is for Linux; on Windows use install.ps1"
  [[ "$EUID" -ne 0 ]] || die "run it as your normal user, not as root"
  command -v curl >/dev/null 2>&1 || die "curl is required"

  TMP="$(mktemp -d)"
  trap cleanup EXIT
  case "$action" in
    install) cmd_install "$version" "$source_build" "$update" ;;
    uninstall) cmd_uninstall ;;
  esac
}

# Last line on purpose: a truncated download defines functions and does nothing.
main "$@"
