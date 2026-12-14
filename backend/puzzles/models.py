import hashlib
import json

from django.db import models

from . import engine


class GameWorld(models.Model):
    number = models.PositiveSmallIntegerField(unique=True)
    name = models.CharField(max_length=40)
    description = models.CharField(max_length=200, blank=True)
    first_level = models.PositiveIntegerField()
    last_level = models.PositiveIntegerField()
    is_active = models.BooleanField(default=True)

    class Meta:
        ordering = ["number"]

    def __str__(self):
        return f"{self.number}. {self.name}"


class Puzzle(models.Model):
    puzzle_id = models.CharField(max_length=32, unique=True)
    seed = models.BigIntegerField()
    graph_json = models.JSONField()  # engine puzzle dict incl. solution
    ruleset = models.CharField(max_length=32, default="visit_all_once")
    ruleset_version = models.PositiveSmallIntegerField(default=engine.RULESET_VERSION)
    difficulty = models.CharField(max_length=16)
    difficulty_score = models.FloatField(default=0)
    generator_version = models.PositiveSmallIntegerField(default=engine.GENERATOR_VERSION)
    checksum = models.CharField(max_length=64, editable=False)

    def compute_checksum(self) -> str:
        return hashlib.sha256(json.dumps(self.graph_json, sort_keys=True).encode()).hexdigest()

    def save(self, *args, **kwargs):
        self.checksum = self.compute_checksum()
        super().save(*args, **kwargs)

    def public_json(self) -> dict:
        """Puzzle definition without the stored solution."""
        return {k: v for k, v in self.graph_json.items() if k != "sol"}

    def __str__(self):
        return self.puzzle_id


class GameLevel(models.Model):
    world = models.ForeignKey(GameWorld, on_delete=models.PROTECT, related_name="levels")
    puzzle = models.OneToOneField(Puzzle, on_delete=models.PROTECT, related_name="level")
    level_number = models.PositiveIntegerField(unique=True)
    is_published = models.BooleanField(default=True)

    class Meta:
        ordering = ["level_number"]
        constraints = [models.UniqueConstraint(fields=["world", "level_number"], name="uniq_world_level")]

    def __str__(self):
        return f"Level {self.level_number}"
