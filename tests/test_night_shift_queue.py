"""Exercise queue setup with a mock mount, without running a gateway or scheduled job."""

import base64
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts/night-shift/night-shift-setup.sh"


@unittest.skipUnless(shutil.which("bash"), "Night Shift queue setup needs Bash")
class NightShiftQueueTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.home = Path(directory.name)
        self.queue = self.home / ".openclaw/workspace/night-shift"
        self.queue.parent.mkdir(parents=True)
        self.other = self.home / "Users/Alice/OKH-Local"
        self.owner = self.home / "Users/Zoë O'Neil/OKH-Local"
        for path in (self.other, self.owner):
            path.mkdir(parents=True)

    def setup_queue(self, *, mounted=True, direct=False):
        script = SCRIPT.read_text(encoding="utf-8")
        # Only run the preflight, queue and link stages. Never run the job installer.
        stages = script[:script.index('echo "== 4.')]
        self.assertNotIn("/Users/*", stages)
        self.assertNotIn("findmnt", stages)
        mocks = """
openclaw() { exit 99; }
wslpath() {
  [[ "$#" == 2 && "$1" == -u && "$2" == "$EXPECTED" && "$MOUNTED" == yes ]] || return 1
  printf '%s\\n' "$MAPPED"
}
"""
        windows = r"D:\Users\Zoë O'Neil\OKH-Local"
        args = [] if direct else [base64.b64encode(windows.encode()).decode()]
        return subprocess.run(
            ["bash", "--noprofile", "--norc", "-c", mocks + stages, "setup", *args],
            env={"HOME": str(self.home), "PATH": "/usr/bin:/bin", "EXPECTED": windows,
                 "MAPPED": str(self.owner), "MOUNTED": "yes" if mounted else "no"},
            cwd=self.home, capture_output=True, text=True, timeout=5,
        )

    def test_invoking_profile_and_existing_queue_are_preserved(self):
        result = self.setup_queue()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.queue.readlink(), self.owner / "night-shift")
        task = self.queue / "queue.md"
        task.write_text("existing task", encoding="utf-8")
        self.assertEqual(self.setup_queue().returncode, 0)
        self.assertEqual(task.read_text(encoding="utf-8"), "existing task")
        self.assertFalse((self.other / "night-shift").exists())

    def test_unmounted_or_direct_setup_keeps_queue_in_workspace(self):
        for options in ({"mounted": False}, {"direct": True}):
            with self.subTest(options=options):
                self.assertEqual(self.setup_queue(**options).returncode, 0)
                self.assertFalse(self.queue.is_symlink())
                self.assertTrue((self.queue / "queue.md").is_file())
                self.assertFalse((self.other / "night-shift").exists())
                self.assertFalse((self.owner / "night-shift").exists())

    def test_missing_profile_directory_never_selects_another_user(self):
        self.owner.rmdir()
        self.assertEqual(self.setup_queue().returncode, 0)
        self.assertFalse(self.queue.is_symlink())
        self.assertTrue((self.queue / "queue.md").is_file())
        self.assertEqual(list(self.other.iterdir()), [])

    def test_different_link_stops_before_writing_even_when_unmounted(self):
        self.queue.symlink_to(self.other)
        for mounted in (True, False):
            with self.subTest(mounted=mounted):
                self.assertNotEqual(self.setup_queue(mounted=mounted).returncode, 0)
                self.assertEqual(self.queue.readlink(), self.other)
                self.assertEqual(list(self.other.iterdir()), [])
                self.assertEqual(list(self.owner.iterdir()), [])

    def test_existing_local_queue_cannot_be_hidden(self):
        self.queue.mkdir()
        self.assertNotEqual(self.setup_queue().returncode, 0)
        self.assertEqual(list(self.queue.iterdir()), [])
        self.assertEqual(list(self.owner.iterdir()), [])
