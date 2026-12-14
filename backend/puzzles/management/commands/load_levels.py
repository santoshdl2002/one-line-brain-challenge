import json

from django.core.management.base import BaseCommand
from django.db import transaction

from puzzles.models import GameLevel, GameWorld, Puzzle

from .generate_levels import DEFAULT_OUT


class Command(BaseCommand):
    help = "Import the level catalogue JSON into the database (idempotent)."

    def add_arguments(self, parser):
        parser.add_argument("--file", default=str(DEFAULT_OUT))

    @transaction.atomic
    def handle(self, *args, file, **opts):
        doc = json.loads(open(file).read())
        worlds = {}
        for w in doc["worlds"]:
            worlds[w["number"]], _ = GameWorld.objects.update_or_create(
                number=w["number"],
                defaults={"name": w["name"], "first_level": w["first"], "last_level": w["last"],
                          "description": f"Levels {w['first']}-{w['last']} ({w['difficulty']})"})
        existing = set(Puzzle.objects.values_list("puzzle_id", flat=True))
        new = [p for p in doc["levels"] if p["id"] not in existing]
        objs = []
        for p in new:
            obj = Puzzle(puzzle_id=p["id"], seed=p["seed"], graph_json=p, difficulty=p["difficulty"],
                         difficulty_score=p.get("score", 0), generator_version=p["gv"])
            obj.checksum = obj.compute_checksum()
            objs.append(obj)
        Puzzle.objects.bulk_create(objs, batch_size=500)
        puzzles = dict(Puzzle.objects.filter(puzzle_id__startswith="classic_").values_list("puzzle_id", "id"))
        have = set(GameLevel.objects.values_list("level_number", flat=True))
        GameLevel.objects.bulk_create([
            GameLevel(level_number=p["level"], world=worlds[p["world"]], puzzle_id=puzzles[p["id"]])
            for p in doc["levels"] if p["level"] not in have], batch_size=500)
        self.stdout.write(self.style.SUCCESS(f"imported {len(new)} new puzzles; {GameLevel.objects.count()} levels total"))
