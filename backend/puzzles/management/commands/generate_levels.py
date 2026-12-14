import json
from pathlib import Path

from django.core.management.base import BaseCommand, CommandError

from puzzles import engine

DEFAULT_OUT = Path(__file__).resolve().parents[2] / "data" / "levels_v1.json"


class Command(BaseCommand):
    help = "Generate, validate and write the deterministic level catalogue (JSON)."

    def add_arguments(self, parser):
        parser.add_argument("--count", type=int, default=engine.TOTAL_LEVELS)
        parser.add_argument("--out", default=str(DEFAULT_OUT))
        parser.add_argument("--copy-to", default="", help="Also write the catalogue here (e.g. the Flutter asset).")

    def handle(self, *args, count, out, copy_to, **opts):
        levels = engine.generate_catalogue(1, count, log=self.stdout.write)
        fps = set()
        for p in levels:
            ok, reason = engine.validate_route(p, p["sol"])
            if not ok:
                raise CommandError(f"{p['id']} invalid: {reason}")
            fps.add(engine.fingerprint(p))
        if len(fps) != len(levels):
            raise CommandError("duplicate puzzles detected")
        doc = {"version": engine.GENERATOR_VERSION, "ruleset_version": engine.RULESET_VERSION,
               "worlds": [{"number": w[0], "name": w[1], "first": w[2], "last": w[3], "difficulty": w[4]}
                          for w in engine.WORLDS],
               "levels": levels}
        data = json.dumps(doc, separators=(",", ":"))
        for target in filter(None, [out, copy_to]):
            Path(target).parent.mkdir(parents=True, exist_ok=True)
            Path(target).write_text(data)
            self.stdout.write(self.style.SUCCESS(f"wrote {len(levels)} validated levels to {target}"))
