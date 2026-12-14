from django.shortcuts import get_object_or_404
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from .models import GameLevel, GameWorld, Puzzle


def _level_meta(lv):
    return {"level_number": lv.level_number, "world": lv.world.number, "puzzle_id": lv.puzzle.puzzle_id,
            "difficulty": lv.puzzle.difficulty, "difficulty_score": lv.puzzle.difficulty_score}


@api_view(["GET"])
@permission_classes([AllowAny])
def worlds(request):
    return Response([{"number": w.number, "name": w.name, "description": w.description,
                      "first_level": w.first_level, "last_level": w.last_level}
                     for w in GameWorld.objects.filter(is_active=True)])


@api_view(["GET"])
@permission_classes([AllowAny])
def world_levels(request, number):
    world = get_object_or_404(GameWorld, number=number, is_active=True)
    qs = world.levels.filter(is_published=True).select_related("puzzle", "world")
    offset = int(request.query_params.get("offset", 0))
    limit = min(int(request.query_params.get("limit", 100)), 500)
    return Response({"count": qs.count(), "results": [_level_meta(lv) for lv in qs[offset:offset + limit]]})


@api_view(["GET"])
@permission_classes([AllowAny])
def level_detail(request, number):
    lv = get_object_or_404(GameLevel.objects.select_related("puzzle", "world"), level_number=number, is_published=True)
    return Response({**_level_meta(lv), "puzzle": lv.puzzle.public_json()})


@api_view(["GET"])
@permission_classes([AllowAny])
def puzzle_detail(request, puzzle_id):
    return Response(get_object_or_404(Puzzle, puzzle_id=puzzle_id).public_json())
