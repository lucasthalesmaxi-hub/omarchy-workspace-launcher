# AUR packaging

`PKGBUILD` installs the plugin into Omarchy's system plugin tree at
`/usr/share/omarchy/shell/plugins/community/ltm.workspace-launcher`. The
Omarchy shell discovers system plugins there; each user can enable the widget
with `omarchy plugin enable ltm.workspace-launcher`.

For a release, update `pkgver` to match `manifest.json`, point `_commit` at
the immutable full commit SHA of the release snapshot (not a tag) and update
`sha256sums` from the downloaded archive, then regenerate metadata from this
directory:

```bash
cd packaging/aur
makepkg --printsrcinfo > .SRCINFO
updpkgsums
makepkg --verifysource
makepkg
```

Publish or update the AUR package by pushing `PKGBUILD` and the generated
`.SRCINFO` to the AUR Git repository named `omarchy-workspace-launcher`. Keep
the source pinned to an immutable commit archive with a verified SHA-256
checksum (never a mutable tag or `SKIP`), and verify that the package contents
include the manifest, all QML/JS files, executables, `lib/*.py`, translations,
examples, preview and license.
