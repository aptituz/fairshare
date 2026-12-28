import unittest

from translation import party, translate


class TranslationTests(unittest.TestCase):
    def test_preserve_merchant_codes_and_dates(self):
        self.assertEqual(translate("FOOD LAB 01/02 ID:FOOD PURCHASE", "Food Lab"),
                         "FOOD LAB 01/02 ID:FOOD KARTENZAHLUNG")

    def test_pipe_format(self):
        text = translate("**ID123|01/02|**1111|USD1.99|ABC|TECH|SUBSCR", "Example")
        self.assertTrue(text.endswith("|TECHNIK|ABO"))
        self.assertEqual(party(text), "ABC")

    def test_processor(self):
        text = translate("PAYPAL DES:INST XFER ID:ABC INDN:TEST", "ABC")
        self.assertIn("SOFORTÜBERWEISUNG", text)
        self.assertEqual(party(text), "ABC")
