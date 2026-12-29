#!/usr/bin/env python3
"""Pathways Explorer in a web browser, served to this computer only.

    python3 web/server.py "/path/to/Pathways Into Darkness.app"

Your copy of the game is exported into a private temporary folder, which is
removed when the server stops.
"""
import argparse
import os
import signal
import socket
import subprocess
import sys
import tempfile
from importlib import metadata
from pathlib import Path

try:
    import flask
except ImportError:
    flask = None

PROJECT = Path(__file__).resolve().parent.parent
# Deliberately fixed: the export holds your game data.
HOST = "127.0.0.1"


class Failed(Exception):
    """A startup problem that is explained to the user without a traceback."""


def export(game, out):
    """Has the Rust exporter write the game at `game` into the folder `out`."""
    command = ["cargo", "run", "--release", "-p", "pid-export", "--",
               os.path.abspath(game), str(out)]
    try:
        status = subprocess.run(command, cwd=PROJECT).returncode
    except FileNotFoundError:
        raise Failed("cargo was not found. Install Rust (https://rustup.rs) "
                     "and check that cargo is on your PATH.") from None
    if status != 0:
        raise Failed(f"Could not export {game}; see the messages above.")


def check_flask():
    if flask is None:
        raise Failed("Flask is not installed. On Fedora: sudo dnf install python3-flask")
    # Older releases ignore TRUSTED_HOSTS without saying so.
    version = metadata.version("flask")
    if tuple(int(part) for part in version.split(".")[:2]) < (3, 1):
        raise Failed(f"Flask {version} is too old: 3.1 or later is needed.")


def check_port(port):
    """Fails now rather than after the export if the port cannot be had."""
    with socket.socket() as probe:
        # As the server does, so a port it has only just left still counts as free.
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            probe.bind((HOST, port))
        except (OSError, OverflowError) as error:
            raise Failed(f"Port {port} cannot be used ({error}). "
                         "Choose another with --port.") from None


def create_app(folder):
    """The web app, serving the export in `folder`."""
    app = flask.Flask(__name__)
    # Refuses other names, so that no web site can reach this through DNS.
    app.config["TRUSTED_HOSTS"] = ["127.0.0.1", "localhost"]

    @app.get("/")
    def index():
        return flask.render_template("index.html")

    @app.get("/data/<path:name>")
    def data(name):
        return flask.send_from_directory(folder, name)

    return app


def stop(*_):
    # Unwinds the stack, so that the temporary folder is removed.
    raise KeyboardInterrupt


def main(argv=None):
    parser = argparse.ArgumentParser(description="Pathways Explorer in a web browser.")
    parser.add_argument("game", help="Pathways Into Darkness.app, or the folder holding it")
    parser.add_argument("--port", type=int, default=5000, help="default: %(default)s")
    args = parser.parse_args(argv)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGHUP, stop)
    try:
        check_flask()
        check_port(args.port)
        with tempfile.TemporaryDirectory(prefix="pathways-explorer-") as folder:
            export(args.game, folder)
            print(f"Pathways Explorer is at http://{HOST}:{args.port}/  (Ctrl-C stops it)",
                  flush=True)
            create_app(folder).run(host=HOST, port=args.port, debug=False,
                                   load_dotenv=False)
    except Failed as problem:
        print(problem, file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
