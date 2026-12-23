"""test_thick_club_pic on CGB hardware."""
import unittest

import test_thick_club_pic


class CGBThickClubPicTest(test_thick_club_pic.ThickClubPicTest):
    cgb = True


class CGBThickClubBattleTest(test_thick_club_pic.ThickClubBattleTest):
    cgb = True


if __name__ == "__main__":
    unittest.main()
