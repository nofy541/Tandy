# Native code provenance

`Vendor/UPSTREAM.txt` pins the exact Samae revision. `Hotd0gShim.h`,
`Hotd0gShim.m`, `bookmark.h` and `bookmark.m` are copied with their original
copyright and licensing notices. Trailing whitespace in `bookmark.m` is
normalized without changing its code. `PosterStore.swift` is adapted from that
revision, with a comment identifying Tandy's changes. Global reset methods
were removed; bounded ZIP extraction, a separate app manifest, readback,
transaction rollback and app-local backups were added.

Upstream: https://github.com/Mikasa-san/Samae

The upstream work credits Simon Münch (lostfnm/hotd0g), ruter's blobswap
and mond helpers. Their notices remain in the corresponding source files.
The source is GPL-3.0; see `Vendor/LICENSE-Samae`.

ZIPFoundation 0.9.21 is obtained as a Swift Package and is MIT-licensed:
https://github.com/weichsel/ZIPFoundation

Wallpaper metadata comes from SerStars/nugget-wallpapers, linked by Cowabunga.
Packs are downloaded only on request, authors are displayed, and no ownership
of community artwork is claimed. Clock artwork has separate provenance and
rights described in `../clock/ARTWORK.md`.
