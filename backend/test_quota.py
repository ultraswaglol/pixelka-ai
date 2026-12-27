import os
import unittest

os.environ["FALLBACK_MODE"] = "true"
os.environ["JWT_SECRET"] = "test-secret-for-quota"

from backend.fallback_db import FallbackInMemoryDB
from backend.quota import AD_REWARD_BONUS, DAILY_REQUEST_LIMIT, IMAGE_REQUEST_COST, should_enforce_quota


class TestDailyQuota(unittest.TestCase):
    def test_defaults_and_platform_enforcement(self):
        self.assertEqual(DAILY_REQUEST_LIMIT, 20)
        self.assertEqual(IMAGE_REQUEST_COST, 3)
        self.assertEqual(AD_REWARD_BONUS, 20)
        self.assertTrue(should_enforce_quota("android"))
        self.assertTrue(should_enforce_quota("ios"))
        self.assertFalse(should_enforce_quota("telegram"))
        self.assertFalse(should_enforce_quota("macos"))

    def test_consume_and_reward_flow(self):
        db = FallbackInMemoryDB()
        acc_id = "acc-test-1"

        q0 = db.get_daily_quota(acc_id)
        self.assertEqual(q0["remaining"], 20)
        self.assertEqual(q0["used_today"], 0)
        self.assertEqual(q0["total_limit"], 20)

        # Spend 17 text requests
        for _ in range(17):
            ok, q = db.consume_daily_quota(acc_id, cost=1)
            self.assertTrue(ok)
        self.assertEqual(q["remaining"], 3)

        # Image turn: 1 for turn + 2 extra = 3 total -> leaves 0
        ok, q = db.consume_daily_quota(acc_id, cost=1)
        self.assertTrue(ok)
        self.assertEqual(q["remaining"], 2)
        ok, q = db.consume_daily_quota(acc_id, cost=2)
        self.assertTrue(ok)
        self.assertEqual(q["remaining"], 0)

        # Next request blocked
        ok, q = db.consume_daily_quota(acc_id, cost=1)
        self.assertFalse(ok)
        self.assertEqual(q["remaining"], 0)

        # Watch rewarded video -> +20 requests
        reward = db.add_ad_reward(acc_id, bonus_requests=20)
        self.assertTrue(reward["ok"])
        self.assertEqual(reward["quota"]["remaining"], 20)
        self.assertEqual(reward["quota"]["bonus_today"], 20)
        self.assertEqual(reward["quota"]["total_limit"], 40)

        # Can send again
        ok, q = db.consume_daily_quota(acc_id, cost=1)
        self.assertTrue(ok)
        self.assertEqual(q["remaining"], 19)


if __name__ == "__main__":
    unittest.main()
