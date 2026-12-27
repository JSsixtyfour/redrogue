"""test_party_menu_dex.py's cases on CGB hardware."""
import unittest

import test_party_menu_dex


class PartyMenuDexCGBTest(test_party_menu_dex.PartyMenuDexTest):
    CGB = True


if __name__ == "__main__":
    unittest.main()
