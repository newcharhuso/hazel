# Where the lock screen comes from

The lock screen started as a port of the one in
[pond-interface](https://github.com/bflycomputer/pond-interface), Copyright (c) 2026 Butterfly Interaction
Inc., under the BSD 3-Clause license in [`LICENSE`](LICENSE), which covers this folder.

Still largely theirs: the password cell grid with its animations and input, the cell shapes and enter
glyphs (the boot splash draws the shapes too), locking, authentication and the unlock transition, and the
caps lock, battery and login helpers. The `Pond.System` module name and `POND_*` variables are theirs too.

Changed or added in Hazel: the layout with its clock, weather, media and power cards, the colours and the
rounded cells, and the wallpaper behind them. Pond's other screens, sky background and artwork that Hazel
does not use were removed.
