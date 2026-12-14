import uuid

from django.test import TestCase
from rest_framework.test import APIClient

from puzzles import engine
from puzzles.models import GameLevel, GameWorld, Puzzle


class ApiFlowTests(TestCase):
    def setUp(self):
        world = GameWorld.objects.create(number=1, name="Awakening", first_level=1, last_level=500)
        self.p = engine.generate(1, engine.seed_for(1))
        pz = Puzzle.objects.create(puzzle_id=self.p["id"], seed=self.p["seed"], graph_json=self.p,
                                   difficulty="beginner")
        GameLevel.objects.create(world=world, puzzle=pz, level_number=1)
        self.c = APIClient()
        r = self.c.post("/api/v1/auth/guest/", {"device_id": "d" * 32}, format="json")
        self.assertEqual(r.status_code, 200)
        self.c.credentials(HTTP_AUTHORIZATION="Token " + r.data["token"])

    def complete(self, route, event_id=None, ms=5000):
        return self.c.post("/api/v1/progress/complete/", {
            "event_id": event_id or str(uuid.uuid4()), "level_id": self.p["id"], "route": route,
            "completion_time_ms": ms, "hints_used": 0}, format="json")

    def test_guest_is_resumable(self):
        r = APIClient().post("/api/v1/auth/guest/", {"device_id": "d" * 32}, format="json")
        self.assertEqual(r.data["profile"]["player_id"], self.c.get("/api/v1/profile/").data["player_id"])

    def test_completion_rewards_once_and_is_idempotent(self):
        ev = str(uuid.uuid4())
        r1 = self.complete(self.p["sol"], ev)
        self.assertEqual(r1.status_code, 200)
        self.assertEqual(r1.data["coins_awarded"], 10)
        r2 = self.complete(self.p["sol"], ev)
        self.assertTrue(r2.data["duplicate"])
        self.complete(self.p["sol"])  # replay with new id: no new level reward
        bal = self.c.get("/api/v1/wallet/").data["balance"]
        self.assertEqual(bal, 20)  # 10 level + 10 "First Connection" achievement
        self.assertEqual(self.c.get("/api/v1/leaderboards/me/").data["rank"], 1)

    def test_forged_routes_rejected(self):
        self.assertEqual(self.complete(list(reversed(self.p["sol"]))[:-1]).status_code, 422)
        self.assertEqual(self.complete(self.p["sol"], ms=10).status_code, 422)  # impossible speed

    def test_sync_and_daily(self):
        r = self.c.post("/api/v1/progress/sync/", {"events": [
            {"event_id": str(uuid.uuid4()), "level_id": self.p["id"], "route": self.p["sol"],
             "completion_time_ms": 4000}]}, format="json")
        self.assertEqual(r.data["results"][0]["status"], "accepted")
        self.assertEqual(r.data["summary"]["levels_completed"], 1)
        d = self.c.get("/api/v1/daily/today/").data
        self.assertNotIn("sol", d["puzzle"])
        from play.models import DailyChallenge
        sol = DailyChallenge.objects.get().puzzle.graph_json["sol"]
        s = self.c.post("/api/v1/daily/submit/", {"route": sol, "completion_time_ms": 9000}, format="json")
        self.assertEqual(s.data["rank"], 1)
        self.assertEqual(len(self.c.get("/api/v1/daily/leaderboard/").data["results"]), 1)
