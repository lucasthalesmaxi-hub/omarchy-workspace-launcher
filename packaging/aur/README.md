# AUR packaging

`PKGBUILD` installs the plugin into Omarchy's system plugin tree at
`/usr/share/omarchy/shell/plugins/community/ltm.workspace-launcher`. The
Omarchy shell discovers system plugins there; each user can enable the widget
with `omarchy plugin enable ltm.workspace-launcher`.

For a release, update `pkgver` to match `manifest.json` and the `vX.Y.Z` Git
tag, then regenerate metadata from this directory:

```bash
cd packaging/aur
makepkg --printsrcinfo > .SRCINFO
makepkg --verifysource
makepkg
```

Publish or update the AUR package by pushing `PKGBUILD` and the generated
`.SRCINFO` to the AUR Git repository named `omarchy-workspace-launcher`. Keep
the source tag immutable and verify that the package contents include the
manifest, all QML/JS files, executables, `lib/*.py`, translations, examples,
preview and license.
