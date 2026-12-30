# Pathways Explorer

A read-only GTK4 browser for the levels, monsters, items, dialogue and pictures of *Pathways Into Darkness* (Mac port v2.2). It is not a playable port, and it ships no game data: point it at your own copy.

    sudo dnf install gtk4-devel
    cargo run --release -p pid-explorer -- "/path/to/Pathways Into Darkness.app"

To add it to your applications instead, with the Nuclear Device from your copy as its icon:

    ./install.sh "/path/to/Pathways Into Darkness.app"

The launcher remembers that path, so run it again if you move the game. `./install.sh --uninstall` removes it.

Tests read the same copy, and skip without it:

    PID_APP="/path/to/Pathways Into Darkness.app" cargo test --workspace

## In a web browser

The same pages, served by Flask 3.1 or later to this computer only. GTK is not needed.

    sudo dnf install python3-flask
    python3 web/server.py "/path/to/Pathways Into Darkness.app"

Or, without installing Flask system-wide, use [uv](https://docs.astral.sh/uv/):

    uv venv .venv
    uv pip install --python .venv/bin/python 'flask>=3.1'
    .venv/bin/python web/server.py "/path/to/Pathways Into Darkness.app"

Open the address it prints; Ctrl-C stops it. Each start exports your copy into a private temporary folder, which is removed on exit. `--port` changes the port from 5000.

There is no password: other accounts on this computer can read the pages while the server runs.

Its tests use made-up data, so they need no copy of the game:

    python3 -m unittest discover web

## How conversations work

Each dead speaker is a small program in a `scri` resource, XORed with the byte position to hide the text. It can show a line (sometimes one of several at random), wait for you to type, branch on what it remembers, check whether you carry a light or the doors are locked, and set a memory that is kept in the saved game.

- Keywords are matched loosely. Each word you type is compared with each keyword by the letters they share in order, and 81% or better counts, so "mullet" passes for "muller". "bye" leaves.
- Some speakers react to you: one shouts you away while you carry a light and only talks properly in the dark.
- Some lines that were written appear never to be heard. Either no keyword leads to them, or they wait on a memory that nothing sets. Five are greetings meant for a speaker who remembers you, and look like scripting bugs: four scripts only record the visit on the branch that already requires the record, and one records an empty value.

This comes from reading the v2.2 code and scripts, not from playing the game.

## Limits

- The data shown is the state a new game starts from.
- Monster and weapon numbers are compiled into the executable, so only the analysed build (SHA-256 `d479e895…00be`) is accepted.
- The map uses the game's own symbols. It shows every square as explored and shows closed doors, which the game hides. Square types 4 and 8, and one kind of marked square, are not identified.
- 53 item records are in use but not in any floor pile. What holds them is unknown.
- Speakers are grouped by faction from a tag in each script, and named only where their own lines give a name.
- Dialogue is listed by keyword. It is found by running each script from a new game, so what you have done elsewhere is not considered beyond light and locked doors. Lines the scripts never reach are listed separately.
- Monsters are shown in the pose they start in. Angled wall textures are not reconstructed.
- Pictures and the map are upscaled with xBR, so they are smoother than the original art.
- No sound.
