from django.contrib import admin, messages

from . import engine
from .models import GameLevel, GameWorld, Puzzle


@admin.register(GameWorld)
class GameWorldAdmin(admin.ModelAdmin):
    list_display = ("number", "name", "first_level", "last_level", "is_active")


@admin.action(description="Validate stored solution against puzzle graph")
def validate_puzzles(modeladmin, request, queryset):
    bad = [p.puzzle_id for p in queryset if not engine.validate_route(p.graph_json, p.graph_json.get("sol", []))[0]]
    if bad:
        modeladmin.message_user(request, f"Invalid: {', '.join(bad[:20])}", messages.ERROR)
    else:
        modeladmin.message_user(request, f"{queryset.count()} puzzle(s) valid.")


@admin.register(Puzzle)
class PuzzleAdmin(admin.ModelAdmin):
    list_display = ("puzzle_id", "difficulty", "difficulty_score", "generator_version")
    list_filter = ("difficulty", "generator_version")
    search_fields = ("puzzle_id",)
    actions = [validate_puzzles]
    readonly_fields = ("checksum",)


@admin.register(GameLevel)
class GameLevelAdmin(admin.ModelAdmin):
    list_display = ("level_number", "world", "puzzle", "is_published")
    list_filter = ("world", "is_published")
    search_fields = ("level_number",)
