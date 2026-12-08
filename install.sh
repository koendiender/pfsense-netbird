#!/bin/sh
#
# Download and install the latest NetBird release for pfSense.
#
# Run on the pfSense box as root (Diagnostics > Command Prompt, or SSH):
#
#   fetch -o - https://raw.githubusercontent.com/koendiender/pfsense-netbird/main/install.sh | sh
#
# or, to pass options:
#
#   fetch -o /tmp/install.sh https://raw.githubusercontent.com/koendiender/pfsense-netbird/main/install.sh
#   sh /tmp/install.sh [-f] [-n] [-t TAG]
#
# Options:
#   -f       Reinstall even if the installed versions match the release
#   -n       Dry run: show what would be installed, change nothing
#   -t TAG   Install the release with this tag (e.g. v0.0.3) instead of the latest
#   -h       Show this help
#
# Environment:
#   NETBIRD_REPO   GitHub repository to fetch releases from
#                  (default: koendiender/pfsense-netbird)

set -eu

REPO="${NETBIRD_REPO:-koendiender/pfsense-netbird}"
API="https://api.github.com/repos/${REPO}/releases"

FORCE=0
DRY_RUN=0
TAG=""

usage() {
	sed -n '2,/^$/s/^# \{0,1\}//p' "$0" 2>/dev/null || true
	exit "${1:-0}"
}

log() { printf '==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

while getopts "fnt:h" opt; do
	case "$opt" in
		f) FORCE=1 ;;
		n) DRY_RUN=1 ;;
		t) TAG="$OPTARG" ;;
		h) usage 0 ;;
		*) usage 1 ;;
	esac
done

[ "$(id -u)" -eq 0 ] || die "this script must be run as root"
command -v pkg >/dev/null 2>&1 || die "pkg not found; is this a pfSense/FreeBSD system?"

# download URL FILE
download() {
	if command -v fetch >/dev/null 2>&1; then
		fetch -q -o "$2" "$1"
	elif command -v curl >/dev/null 2>&1; then
		curl -fsSL -o "$2" "$1"
	else
		die "neither fetch nor curl is available"
	fi
}

case "$(uname -m)" in
	amd64|x86_64) ARCH="x86_64" ;;
	arm64|aarch64) ARCH="aarch64" ;;
	*) die "unsupported architecture: $(uname -m)" ;;
esac

WORKDIR=$(mktemp -d /tmp/netbird-install.XXXXXX)
trap 'rm -rf "$WORKDIR"' EXIT INT TERM

if [ -n "$TAG" ]; then
	RELEASE_URL="${API}/tags/${TAG}"
else
	RELEASE_URL="${API}/latest"
fi

log "Looking up release from ${RELEASE_URL}"
download "$RELEASE_URL" "$WORKDIR/release.json" || die "could not fetch release information"

RELEASE_TAG=$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$WORKDIR/release.json" | head -n 1)
[ -n "$RELEASE_TAG" ] || die "could not determine the release tag"

ASSET_URLS=$(grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' "$WORKDIR/release.json" \
	| sed 's/.*"\(https:[^"]*\)"$/\1/')

# find_asset PREFIX: print the URL of the PREFIX-<version>-$ARCH.pkg asset
find_asset() {
	printf '%s\n' "$ASSET_URLS" | grep "/$1-[0-9][^/]*-${ARCH}\.pkg\$" | head -n 1
}

NETBIRD_URL=$(find_asset netbird)
PFSENSE_URL=$(find_asset pfSense-pkg-NetBird)

[ -n "$NETBIRD_URL" ] || die "release ${RELEASE_TAG} has no netbird package for ${ARCH}"
[ -n "$PFSENSE_URL" ] || die "release ${RELEASE_TAG} has no pfSense-pkg-NetBird package for ${ARCH}"

# asset_version URL PREFIX: netbird-0.85.0-x86_64.pkg -> 0.85.0
asset_version() {
	basename "$1" | sed "s/^$2-\(.*\)-${ARCH}\.pkg\$/\1/"
}

# installed_version PKGNAME: print the installed version, or nothing
installed_version() {
	pkg query '%v' "$1" 2>/dev/null || true
}

NETBIRD_NEW=$(asset_version "$NETBIRD_URL" netbird)
PFSENSE_NEW=$(asset_version "$PFSENSE_URL" pfSense-pkg-NetBird)
NETBIRD_OLD=$(installed_version netbird)
PFSENSE_OLD=$(installed_version pfSense-pkg-NetBird)

log "Release ${RELEASE_TAG} (${ARCH})"
printf '    netbird:              installed %-10s release %s\n' "${NETBIRD_OLD:-none}" "$NETBIRD_NEW"
printf '    pfSense-pkg-NetBird:  installed %-10s release %s\n' "${PFSENSE_OLD:-none}" "$PFSENSE_NEW"

needs_install() {
	[ "$FORCE" -eq 1 ] || [ "$1" != "$2" ]
}

INSTALL_NETBIRD=0
INSTALL_PFSENSE=0
needs_install "$NETBIRD_OLD" "$NETBIRD_NEW" && INSTALL_NETBIRD=1
needs_install "$PFSENSE_OLD" "$PFSENSE_NEW" && INSTALL_PFSENSE=1

if [ "$INSTALL_NETBIRD" -eq 0 ] && [ "$INSTALL_PFSENSE" -eq 0 ]; then
	log "Already up to date (use -f to reinstall)"
	exit 0
fi

if [ "$DRY_RUN" -eq 1 ]; then
	[ "$INSTALL_NETBIRD" -eq 1 ] && log "Would install ${NETBIRD_URL}"
	[ "$INSTALL_PFSENSE" -eq 1 ] && log "Would install ${PFSENSE_URL}"
	log "Dry run: nothing changed"
	exit 0
fi

NETBIRD_PKG="$WORKDIR/$(basename "$NETBIRD_URL")"
PFSENSE_PKG="$WORKDIR/$(basename "$PFSENSE_URL")"

if [ "$INSTALL_NETBIRD" -eq 1 ]; then
	log "Downloading $(basename "$NETBIRD_URL")"
	download "$NETBIRD_URL" "$NETBIRD_PKG" || die "download failed: ${NETBIRD_URL}"
fi
if [ "$INSTALL_PFSENSE" -eq 1 ]; then
	log "Downloading $(basename "$PFSENSE_URL")"
	download "$PFSENSE_URL" "$PFSENSE_PKG" || die "download failed: ${PFSENSE_URL}"
fi

# netbird must be installed first: pfSense-pkg-NetBird depends on it.
if [ "$INSTALL_NETBIRD" -eq 1 ]; then
	log "Installing netbird ${NETBIRD_NEW}"
	if [ -n "$NETBIRD_OLD" ]; then
		pkg add -f "$NETBIRD_PKG"
	else
		pkg add "$NETBIRD_PKG"
	fi
fi

if [ "$INSTALL_PFSENSE" -eq 1 ]; then
	# Reinstalling the pfSense package runs its deinstall/install hooks,
	# which stop and start the NetBird service and register it with pfSense.
	log "Installing pfSense-pkg-NetBird ${PFSENSE_NEW}"
	pkg add -f "$PFSENSE_PKG"
elif [ -x /usr/local/bin/netbird ]; then
	# Only the netbird binary changed: restart the running service so the
	# new version takes over.
	if pgrep -x netbird >/dev/null 2>&1; then
		log "Restarting the NetBird service"
		/usr/local/bin/netbird service restart || true
	fi
fi

log "Done. NetBird is under VPN > NetBird in the pfSense web UI."
