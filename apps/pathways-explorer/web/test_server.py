"""Tests with a made-up export; no game data and no cargo are needed."""
import contextlib
import io
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import server


class FakeCargo(unittest.TestCase):
    """Puts only a stand-in `cargo` on PATH and keeps temporary folders here."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        (self.folder / "tmp").mkdir()
        for patch in (mock.patch.dict(os.environ, {"PATH": str(self.folder)}),
                      mock.patch.object(tempfile, "tempdir", str(self.folder / "tmp"))):
            patch.start()
            self.addCleanup(patch.stop)

    def cargo(self, script):
        path = self.folder / "cargo"
        path.write_text("#!/bin/sh\n" + script + "\n")
        path.chmod(0o755)


class Export(FakeCargo):
    def test_passes_the_absolute_app_and_output_folder(self):
        self.cargo(f'echo "$@" > "{self.folder}/arguments"')
        server.export("Game.app", "/out")
        self.assertEqual(
            (self.folder / "arguments").read_text().strip(),
            f"run --release -p pid-export -- {os.path.abspath('Game.app')} /out")

    def test_reports_a_failed_export(self):
        self.cargo("exit 3")
        with self.assertRaisesRegex(server.Failed, "Could not export"):
            server.export("Game.app", "/out")

    def test_reports_missing_cargo(self):
        with self.assertRaisesRegex(server.Failed, "cargo was not found"):
            server.export("Game.app", "/out")


class Startup(FakeCargo):
    def run_main(self):
        errors = io.StringIO()
        with contextlib.redirect_stderr(errors), contextlib.redirect_stdout(io.StringIO()):
            status = server.main(["Game.app"])
        return status, errors.getvalue()

    def test_missing_flask_is_explained(self):
        with mock.patch.object(server, "flask", None):
            status, errors = self.run_main()
        self.assertEqual(status, 1)
        self.assertIn("python3-flask", errors)

    @unittest.skipIf(server.flask is None, "Flask is not installed")
    def test_failed_export_exits_non_zero_and_leaves_nothing(self):
        self.cargo("exit 1")
        with mock.patch.object(server.signal, "signal"):
            status, errors = self.run_main()
        self.assertEqual(status, 1)
        self.assertIn("Could not export", errors)
        self.assertEqual(list((self.folder / "tmp").iterdir()), [])


@unittest.skipIf(server.flask is None, "Flask is not installed")
class Pages(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        out = Path(folder.name) / "out"
        (out / "levels").mkdir(parents=True)
        (out / "index.json").write_text('{"game": "made up"}')
        (out / "levels" / "0.json").write_text("{}")
        (Path(folder.name) / "secret").write_text("outside")
        self.client = server.create_app(str(out)).test_client()

    def get(self, path, **kwargs):
        response = self.client.get(path, **kwargs)
        self.addCleanup(response.close)
        return response

    def test_serves_the_page_its_files_and_the_export(self):
        for path in ("/", "/static/app.js", "/static/style.css", "/static/icon.svg",
                     "/data/index.json", "/data/levels/0.json"):
            with self.subTest(path):
                self.assertEqual(self.get(path).status_code, 200)

    def test_nothing_outside_the_export_is_served(self):
        for path in ("/data/../secret", "/data/%2e%2e/secret", "/data/levels/../../secret",
                     "/data/..%2fsecret"):
            with self.subTest(path):
                self.assertEqual(self.get(path).status_code, 404)

    def test_only_local_host_names_are_trusted(self):
        for host, status in (("127.0.0.1:5000", 200), ("localhost:5000", 200),
                             ("example.com", 400), ("127.0.0.1.example.com", 400)):
            with self.subTest(host):
                response = self.get("/data/index.json", headers={"Host": host})
                self.assertEqual(response.status_code, status)


if __name__ == "__main__":
    unittest.main()
