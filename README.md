# NetBird Package for pfSense

![My Logo](assets/netbird.png)

## Build Instructions

Use **FreeBSD 15.0-CURRENT** as your base system for building the package.

### Steps:

```
git clone git@github.com:netbirdio/pfsense-netbird.git
cd pfSense-pkg-NetBird/
make
make package
```

The `make package` command will generate a file like:

```
/work/pkg/pfSense-pkg-NetBird-<version>.pkg
```

You can then transfer this file to your pfSense system and install it manually.

## Installation on pfSense

### Automatic

Run this on pfSense as root (SSH, or **Diagnostics > Command Prompt**). It
downloads the latest release from GitHub and installs or upgrades both packages:

```
fetch -o - https://raw.githubusercontent.com/koendiender/pfsense-netbird/main/install.sh | sh
```

Packages already at the release version are skipped. To pass options, download
the script first:

```
fetch -o /tmp/install.sh https://raw.githubusercontent.com/koendiender/pfsense-netbird/main/install.sh
sh /tmp/install.sh -n          # dry run: show what would be installed
sh /tmp/install.sh -f          # reinstall even if up to date
sh /tmp/install.sh -t v0.0.3   # install a specific release
```

### Manual

To install the package manually on pfSense:

```
pkg add netbird-<version>.pkg

pkg add -f pfSense-pkg-NetBird-<version>.pkg
```

Once installed, **NetBird** will appear under the **VPN** menu in the pfSense Web UI.