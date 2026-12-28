# Pathways Explorer

A read-only GTK4 browser for the levels, monsters, items, dialogue and pictures of *Pathways Into Darkness* (Mac port v2.2). It is not a playable port, and it ships no game data: point it at your own copy.

    sudo dnf install gtk4-devel
    cargo run --release -p pid-explorer -- "/path/to/Pathways Into Darkness.app"

To add it to your applications with an icon instead:

    ./install.sh "/path/to/Pathways Into Darkness.app"

The launcher remembers that path, so run it again if you move the game. `./install.sh --uninstall` removes it.

Tests read the same copy, and skip without it:

    PID_APP="/path/to/Pathways Into Darkness.app" cargo test -p pid-data

## Limits

- The data shown is the state a new game starts from.
- Monster and weapon numbers are compiled into the executable, so only the analysed build (SHA-256 `d479e895…00be`) is accepted.
- The map uses the game's own symbols. It shows every square as explored and shows closed doors, which the game hides. Square types 4 and 8, and one kind of marked square, are not identified.
- 53 item records are in use but not in any floor pile. What holds them is unknown.
- Dialogue shows each body's topics and lines, not which topic leads to which line.
- Monsters are shown in the pose they start in. Angled wall textures are not reconstructed.
- No sound.
