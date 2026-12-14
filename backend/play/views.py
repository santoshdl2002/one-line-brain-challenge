import datetime

from django.conf import settings
from django.db.models import Count, Sum
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import api_view
from rest_framework.response import Response

from . import services
from .models import ChallengeAttempt, PlayerAchievement, PlayerProgress

TIE_BREAK = "stars desc, levels desc, earliest time the total was reached"


def _board(qs, user, limit=100):
    rows = list(services.standings(qs)[:limit])
    out = [{"rank": i + 1, "player_id": r["player_id"], "nickname": r["player__profile__nickname"],
            "avatar": r["player__profile__avatar"], "stars": r["stars"], "levels": r["levels"]}
           for i, r in enumerate(rows)]
    me = next((r for r in out if r["player_id"] == user.id), None)
    return {"results": out, "me": me, "tie_break": TIE_BREAK}


def _week_start():
    now = timezone.now()
    return (now - datetime.timedelta(days=now.weekday())).replace(hour=0, minute=0, second=0, microsecond=0)


@api_view(["GET"])
def progress(request):
    rows = PlayerProgress.objects.filter(player=request.user).select_related("level")
    return Response([{"level": p.level.level_number, "stars": p.stars, "best_time_ms": p.best_time_ms,
                      "updated_at": p.updated_at} for p in rows])


@api_view(["POST"])
def progress_complete(request):
    result = services.process_completion(request.user, request.data)
    code = status.HTTP_200_OK if result["status"] == "accepted" else status.HTTP_422_UNPROCESSABLE_ENTITY
    return Response(result, status=code)


@api_view(["POST"])
def progress_sync(request):
    events = request.data.get("events", [])
    if not isinstance(events, list) or len(events) > 200:
        return Response({"error": {"code": "invalid", "message": "events must be a list of at most 200"}},
                        status=status.HTTP_400_BAD_REQUEST)
    results = [services.process_completion(request.user, e if isinstance(e, dict) else {}) for e in events]
    return Response({"results": results, "summary": _summary(request.user)})


def _summary(user):
    agg = PlayerProgress.objects.filter(player=user).aggregate(levels=Count("id"), stars=Sum("stars"))
    prof = user.profile
    highest = PlayerProgress.objects.filter(player=user).order_by("-level__level_number").values_list(
        "level__level_number", flat=True).first() or 0
    return {"levels_completed": agg["levels"], "stars": agg["stars"] or 0, "highest_level": highest,
            "xp": prof.xp, "player_level": prof.player_level, "coins": services.wallet_balance(user),
            "daily_completed": ChallengeAttempt.objects.filter(player=user).count()}


@api_view(["GET"])
def progress_summary(request):
    return Response(_summary(request.user))


@api_view(["GET"])
def daily_today(request):
    ch = services.daily_for(timezone.now().date())
    mine = ChallengeAttempt.objects.filter(player=request.user, challenge=ch).first()
    return Response({"date": ch.challenge_date.isoformat(), "reward": ch.reward, "puzzle": ch.puzzle.public_json(),
                     "my_best_ms": mine.duration_ms if mine else None,
                     "my_rank": services.daily_rank(ch, mine.duration_ms) if mine else None,
                     "players": ch.attempts.count()})


@api_view(["POST"])
def daily_submit(request):
    result = services.submit_daily(request.user, request.data)
    code = status.HTTP_200_OK if result["status"] == "accepted" else status.HTTP_422_UNPROCESSABLE_ENTITY
    return Response(result, status=code)


@api_view(["GET"])
def daily_history(request):
    rows = ChallengeAttempt.objects.filter(player=request.user).select_related("challenge").order_by(
        "-challenge__challenge_date")[:30]
    return Response([{"date": a.challenge.challenge_date.isoformat(), "best_ms": a.duration_ms,
                      "rank": services.daily_rank(a.challenge, a.duration_ms)} for a in rows])


@api_view(["GET"])
def daily_leaderboard(request):
    date = request.query_params.get("date") or timezone.now().date().isoformat()
    try:
        ch = services.daily_for(datetime.date.fromisoformat(date))
    except ValueError:
        return Response({"error": {"code": "invalid", "message": "date must be YYYY-MM-DD"}}, status=400)
    rows = ch.attempts.select_related("player__profile").order_by("duration_ms", "submitted_at")[:100]
    return Response({"date": date, "tie_break": "fastest time, then earliest submission", "results": [
        {"rank": i + 1, "player_id": a.player_id, "nickname": a.player.profile.nickname, "time_ms": a.duration_ms}
        for i, a in enumerate(rows)]})


@api_view(["GET"])
def leaderboard_global(request):
    return Response(_board(PlayerProgress.objects.all(), request.user))


@api_view(["GET"])
def leaderboard_weekly(request):
    return Response({**_board(PlayerProgress.objects.filter(first_completed_at__gte=_week_start()), request.user),
                     "week_start": _week_start().date().isoformat()})


@api_view(["GET"])
def leaderboard_friends(request):
    return Response({"results": [], "note": "Friends ranking arrives with Google sign-in (V1.1)."})


@api_view(["GET"])
def leaderboard_me(request):
    rows = list(services.standings(PlayerProgress.objects.all()))
    rank = next((i + 1 for i, r in enumerate(rows) if r["player_id"] == request.user.id), None)
    return Response({"rank": rank, "players": len(rows), **_summary(request.user), "tie_break": TIE_BREAK})


@api_view(["GET"])
def wallet(request):
    w = request.user.wallet if hasattr(request.user, "wallet") else None
    tx = w.transactions.order_by("-id")[:20] if w else []
    return Response({"balance": services.wallet_balance(request.user), "transactions": [
        {"amount": t.amount, "type": t.type, "reference": t.reference, "created_at": t.created_at} for t in tx]})


@api_view(["GET"])
def shop_products(request):
    return Response(settings.SHOP_PRODUCTS)


@api_view(["POST"])
def purchase_verify(request):
    # Needs Google Play Developer API service-account credentials; never grant entitlements without it.
    return Response({"error": {"code": "not_configured",
                               "message": "Google Play purchase verification is not configured on this server"}},
                    status=status.HTTP_501_NOT_IMPLEMENTED)


@api_view(["GET"])
def achievements(request):
    have = dict(PlayerAchievement.objects.filter(player=request.user).values_list("code", "unlocked_at"))
    return Response([{**a, "unlocked_at": have.get(a["code"])} for a in services.ACHIEVEMENTS])
