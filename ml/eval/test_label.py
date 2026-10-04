"""Tests for label.py's file handling (no ffmpeg, no clips): python3 -m unittest discover -s ml/eval"""
import copy
import json
import tempfile
import unittest
from pathlib import Path

import label

HERE = Path(__file__).resolve().parent


class LabelFileTests(unittest.TestCase):
    def setUp(self):
        self.example = json.loads((HERE / "example.labels.json").read_text())

    def test_example_is_valid(self):
        self.assertEqual(label.check(self.example), [])

    def test_refuses_other_schemas_and_versions(self):
        doc = copy.deepcopy(self.example)
        doc["version"] = 2
        self.assertTrue(label.check(doc)[0].startswith("fatal:"))
        doc["version"], doc["schema"] = 1, "other"
        self.assertTrue(label.check(doc)[0].startswith("fatal:"))

    def test_flags_bad_values(self):
        doc = copy.deepcopy(self.example)
        doc["deliveries"][0]["headMoved"] = "MAYBE"
        doc["deliveries"][1]["bounce"] = {"frame": 10, "u": 1, "v": 2}   # before its release (1864)
        doc["deliveries"][2]["releaseFrame"] = 1.5
        problems = "\n".join(label.check(doc))
        self.assertIn("d1: headMoved", problems)
        self.assertIn("d2: bounce frame is not after the release", problems)
        self.assertIn("d3: releaseFrame", problems)

    def test_add_set_and_renumber(self):
        doc = label.new_file({"file": "x.mov", "fps": 240, "width": 1080, "height": 1920}, "SIDE_ON_OFF", "RIGHT", "SPIN", "founder")
        doc["deliveries"].append(label.blank_delivery(500))
        doc["deliveries"].append(label.blank_delivery(100))
        label.renumber(doc)
        self.assertEqual([(d["id"], d["releaseFrame"]) for d in doc["deliveries"]], [("d1", 100), ("d2", 500)])
        label.set_field(doc, "d2", "firstMovement", "BACK")
        label.set_field(doc, "d2", "lengthM", "7.5")
        label.set_field(doc, "d1", "releaseFrame", "CANT_TELL")
        self.assertEqual(doc["deliveries"][1]["firstMovement"], "BACK")
        self.assertEqual(doc["deliveries"][1]["lengthM"], 7.5)
        self.assertEqual(label.check(doc), [])
        with self.assertRaises(SystemExit):
            label.set_field(doc, "d2", "headMoved", "PERHAPS")
        with self.assertRaises(SystemExit):
            label.set_field(doc, "d9", "headMoved", "YES")

    def test_labels_live_next_to_the_clip(self):
        with tempfile.TemporaryDirectory() as tmp:
            clip = Path(tmp) / "ses_1.mov"
            self.assertEqual(label.labels_path(clip), Path(tmp) / "ses_1.mov.labels.json")
            label.save(label.labels_path(clip), copy.deepcopy(self.example))
            self.assertEqual(label.load(label.labels_path(clip))["deliveries"][0]["id"], "d1")


if __name__ == "__main__":
    unittest.main()
