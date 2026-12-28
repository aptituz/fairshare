import unittest

from benchmark import teaching_rows


class TeacherTests(unittest.TestCase):
    def test_excludes_whole_alias_family_and_truncated_holdout(self):
        groups = [["Mode", "Testhaus", "Beispiel"], ["Mode", "Musterhandel ABCDEF"]]
        rows = teaching_rows(groups, {"beispiel", "musterhandel"}, {"Mode"}, {})
        fields = {field for field, _ in rows}
        self.assertNotIn("testhaus", fields)
        self.assertNotIn("musterhandel", fields)
        self.assertIn("musterhandel abcdef", fields)

    def test_conflicting_labels_and_unsupported_types(self):
        groups = [["Mode", "Test"], ["Café", "Test"], ["Bank", "Finanz"]]
        self.assertEqual(teaching_rows(groups, set(), {"Mode", "Café"}, {}), [])

    def test_public_label_has_priority(self):
        rows = teaching_rows([["Mode", "Test"]], set(), {"Mode"}, {"test": ("Test", "Café")})
        self.assertNotIn(("test", "Mode"), rows)


class ExpandedTests(unittest.TestCase):
    def test_expanded_aliases_respect_holdout(self):
        rows = teaching_rows([["Mode", "Muster Markt"]], {"mustermkt"}, {"Mode"}, {}, True)
        self.assertNotIn(("muster mkt", "Mode"), rows)
        self.assertIn(("muster markt", "Mode"), rows)

    def test_matcher_abstains_on_collisions_and_unknowns(self):
        from identity import Matcher
        matcher = Matcher([["Mode", "Nordstern", "Gemeinsam"], ["Café", "Westwind", "Gemeinsam"]])
        self.assertEqual(list(matcher.predict(["Nord.stern", "Gemeinsam", "XYZ", ""])),
                         ["Nordstern", "", "", ""])
