from django.test import SimpleTestCase

from . import engine


class EngineTests(SimpleTestCase):
    def test_generated_levels_are_valid_and_deterministic(self):
        for level in (1, 2, 3, 40, 700, 2000, 3333, 4999, 5000):
            a = engine.generate(level, engine.seed_for(level))
            b = engine.generate(level, engine.seed_for(level))
            self.assertEqual(a, b)
            self.assertEqual(engine.validate_route(a, a["sol"]), (True, "ok"))

    def test_validator_rejects_bad_routes(self):
        p = {"nodes": [[0, 0], [1, 0], [2, 0]], "edges": [[0, 1], [1, 2]], "start": [], "end": []}
        self.assertTrue(engine.validate_route(p, [2, 1, 0])[0])
        self.assertFalse(engine.validate_route(p, [0, 2, 1])[0])  # non-edge
        self.assertFalse(engine.validate_route(p, [0, 1])[0])  # incomplete
        self.assertFalse(engine.validate_route(p, [0, 1, 1])[0])  # revisit
        self.assertFalse(engine.validate_route({**p, "start": [0]}, [2, 1, 0])[0])
        self.assertFalse(engine.validate_route(p, "0,1,2")[0])

    def test_solver_counts(self):
        p = {"nodes": [[0, 0], [1, 0], [2, 0]], "edges": [[0, 1], [1, 2]], "start": [], "end": []}
        self.assertEqual(engine.count_solutions(p), (2, True))
