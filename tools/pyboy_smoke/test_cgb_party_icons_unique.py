"""Bill's PC species icons on CGB: test_party_icons_unique.BillsPCIconTest with cgb = True.

A module of its own because run_smoke.py picks each module's hardware mode from
its name (test_cgb_* is CGB). The base class is reached through its module, not
imported by name, so this module does not also collect the DMG class.
"""
from __future__ import annotations

import unittest

import test_party_icons_unique as base


class BillsPCIconCGBTest(base.BillsPCIconTest):
    cgb = True


if __name__ == "__main__":
    unittest.main()
