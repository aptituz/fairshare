import unittest

from compact import options


class CatalogFilters(unittest.TestCase):
    def test_conflicting_names_or_sectors_excluded_from_strict_catalog(self):
        for names, sectors in [(1, 2), (2, 1)]:
            self.assertEqual(set(options(8, names, sectors, 2, True)), {"full", "repeated"})

    def test_frequency_and_sector_filters(self):
        self.assertIn("retail_chains", set(options(8, 1, 1, 2, True)))
        self.assertNotIn("retail_chains", set(options(8, 1, 1, 2, False)))
        self.assertNotIn("chains", set(options(8, 1, 1, 1, True)))
