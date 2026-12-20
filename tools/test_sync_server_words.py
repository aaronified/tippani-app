"""Tests for tools/sync_server_words.py. Run with: python3 -m unittest discover -s tools -p 'test_*.py'"""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sync_server_words as sw  # noqa: E402

APP = (
    "# the fill chooser\n"
    "anthologies.fill.shelf.label = A shelf\n"
    "anthologies.fill.tag.label = A tag\n"
    "web.only.label = Only the web had this\n"
    "\n"
    "maths.label = a = b\n"
)
SERVER = (
    "# A shelf STATE, not a shelf\n"
    "anthologies.fill.shelf.label = A shelf state\n"
    "anthologies.fill.tag.label = A tag\n"
    "maths.label = a = b\n"
    "new.server.label = Something new\n"
    "blank.label =\n"
)


class SyncTest(unittest.TestCase):
    def test_changed_words_are_carried_over_and_nothing_else_moves(self):
        text, changed, gone = sw.sync(APP, SERVER)
        self.assertEqual(changed, ["anthologies.fill.shelf.label"])
        self.assertEqual(
            text,
            APP.replace("A shelf\n", "A shelf state\n"),
            "comments, order and the app's own lines stay",
        )

    def test_a_token_the_server_dropped_is_reported_and_kept(self):
        text, _, gone = sw.sync(APP, SERVER)
        self.assertEqual(gone, ["web.only.label"])
        self.assertIn("web.only.label = Only the web had this", text)

    def test_a_new_server_token_is_not_added_and_an_empty_value_changes_nothing(self):
        text, _, _ = sw.sync(APP + "blank.label = Kept\n", SERVER)
        self.assertNotIn("new.server.label", text)
        self.assertIn("blank.label = Kept", text)

    def test_the_first_equals_splits(self):
        self.assertEqual(sw.entries("maths.label = a = b\n"), {"maths.label": "a = b"})


if __name__ == "__main__":
    unittest.main()
