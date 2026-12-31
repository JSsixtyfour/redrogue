"""test_ledge_hop in CGB mode (the runner takes the mode from the module name)."""
from __future__ import annotations

import unittest

import test_ledge_hop


class CgbLedgeHopTest(test_ledge_hop.LedgeHopTest):
    CGB = True


if __name__ == "__main__":
    unittest.main()
