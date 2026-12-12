# macOS port

Build (needs the Xcode Command Line Tools):

    mkdir -p ~/.config/openlogi/bin
    swiftc -O snap.swift -o ~/.config/openlogi/bin/snap

In `~/.config/openlogi/config.toml`, bind a ring slot with `RunShellCommand`
(`OpenApplication` would open a Terminal window on macOS):

    [devices."serial:XXXX".action_ring.default.slots]
    BottomLeft = { label = "Snap Left", icon = "ArrowLeft", action = { RunShellCommand = "'/Users/<you>/.config/openlogi/bin/snap' left" } }

If there is no `action_ring` table yet, list all eight slots: any slot left out becomes empty.
Quit and reopen OpenLogi after editing. Each run is logged to `~/.config/openlogi/snap.log`.
