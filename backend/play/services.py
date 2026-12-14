"""Server-authoritative game logic: route validation, rewards, achievements."""
from django.conf import settings
from django.db import IntegrityError, transaction
from django.db.models import Count, F, Max, Sum
from django.utils import timezone

from accounts.models import PlayerProfile
from puzzles import engine
from puzzles.models import GameLevel, Puzzle

from .models import (ChallengeAttempt, DailyChallenge, PlayerAchievement, PlayerProgress, SyncEvent, Wallet,
                     WalletTransaction)

MIN_MS_PER_NODE = 80  # faster than this is treated as impossible
MAX_TIME_MS = 24 * 3600 * 1000

ACHIEVEMENTS = [
    {"code": "first_connection", "title": "First Connection", "description": "Complete the first level", "reward": 10},
    {"code": "perfect_brain", "title": "Perfect Brain", "description": "Complete 50 levels", "reward": 50},
    {"code": "puzzle_master", "title": "Puzzle Master", "description": "Complete 500 levels", "reward": 200},
    {"code": "daily_champion", "title": "Daily Champion", "description": "Complete seven daily challenges", "reward": 100},
    {"code": "speed_genius", "title": "Speed Genius", "description": "Solve 10 puzzles in one Time Attack run", "reward": 50},
    {"code": "world_explorer", "title": "World Explorer", "description": "Complete one entire world", "reward": 150},
    {"code": "grandmaster", "title": "Grandmaster", "description": "Complete all 5,000 Classic levels", "reward": 1000},
]


def stars_for(hints_used: int) -> int:
    return 3 if hints_used <= 0 else (2 if hints_used == 1 else 1)


def credit(user, amount: int, type_: str, key: str, reference: str = "") -> bool:
    """Idempotent wallet credit. Returns False if this key was already applied."""
    wallet, _ = Wallet.objects.get_or_create(player=user)
    try:
        with transaction.atomic():
            WalletTransaction.objects.create(wallet=wallet, amount=amount, type=type_, idempotency_key=key,
                                             reference=reference)
            Wallet.objects.filter(pk=wallet.pk).update(cached_balance=F("cached_balance") + amount)
        return True
    except IntegrityError:
        return False


def _check_timing(route, ms):
    if not isinstance(ms, int) or ms < MIN_MS_PER_NODE * len(route) or ms > MAX_TIME_MS:
        return "implausible completion time"
    return None


def evaluate_achievements(user) -> list[str]:
    done = PlayerProgress.objects.filter(player=user)
    count = done.count()
    have = set(PlayerAchievement.objects.filter(player=user).values_list("code", flat=True))
    earned = []
    checks = {
        "first_connection": count >= 1,
        "perfect_brain": count >= 50,
        "puzzle_master": count >= 500,
        "grandmaster": count >= engine.TOTAL_LEVELS,
        "daily_champion": ChallengeAttempt.objects.filter(player=user).count() >= 7,
        "world_explorer": any(
            done.filter(level__level_number__range=(w[2], w[3])).count() == w[3] - w[2] + 1 for w in engine.WORLDS
        ) if count >= 500 else False,
    }
    rewards = {a["code"]: a["reward"] for a in ACHIEVEMENTS}
    for code, ok in checks.items():
        if ok and code not in have:
            _, created = PlayerAchievement.objects.get_or_create(player=user, code=code)
            if created:
                credit(user, rewards[code], "achievement", f"ach:{code}", code)
                earned.append(code)
    return earned


def _completion(user, payload) -> dict:
    route = payload.get("route")
    level_id = payload.get("level_id")
    level = GameLevel.objects.select_related("puzzle").filter(puzzle__puzzle_id=level_id, is_published=True).first()
    if level is None:
        return {"status": "rejected", "reason": "unknown level"}
    if payload.get("puzzle_seed") not in (None, level.puzzle.seed):
        return {"status": "rejected", "reason": "puzzle seed mismatch"}
    ok, reason = engine.validate_route(level.puzzle.graph_json, route)
    if not ok:
        return {"status": "rejected", "reason": reason}
    ms = payload.get("completion_time_ms")
    bad = _check_timing(route, ms)
    if bad:
        return {"status": "rejected", "reason": bad}
    stars = stars_for(int(payload.get("hints_used", 0) or 0))

    with transaction.atomic():
        prog, created = PlayerProgress.objects.select_for_update().get_or_create(
            player=user, level=level, defaults={"stars": stars, "best_time_ms": ms})
        old_stars = 0 if created else prog.stars
        if not created:
            prog.stars = max(prog.stars, stars)
            prog.best_time_ms = min(prog.best_time_ms or ms, ms)
            prog.save()
        xp_gain = 10 * max(0, prog.stars - old_stars) + (5 if created else 0)
        if xp_gain:
            PlayerProfile.objects.filter(user=user).update(xp=F("xp") + xp_gain)
    coins = settings.COINS_PER_NEW_LEVEL if created and credit(
        user, settings.COINS_PER_NEW_LEVEL, "level_reward", f"level:{level.level_number}", level_id) else 0
    return {"status": "accepted", "level": level.level_number, "stars": prog.stars, "best_time_ms": prog.best_time_ms,
            "new": created, "xp_gained": xp_gain, "coins_awarded": coins,
            "achievements": evaluate_achievements(user)}


def process_completion(user, payload: dict) -> dict:
    """Idempotent: the same event_id always returns the first stored result."""
    event_id = str(payload.get("event_id", ""))[:64]
    if len(event_id) < 8:
        return {"event_id": event_id, "status": "rejected", "reason": "event_id required"}
    prior = SyncEvent.objects.filter(event_id=event_id).first()
    if prior:
        if prior.player_id != user.id:
            return {"event_id": event_id, "status": "rejected", "reason": "event_id conflict"}
        return {"event_id": event_id, **prior.result, "duplicate": True}
    result = _completion(user, payload)
    try:
        SyncEvent.objects.create(event_id=event_id, player=user, event_type="level_completed", payload=payload,
                                 status=result["status"], result=result)
    except IntegrityError:  # concurrent retry of the same event
        prior = SyncEvent.objects.get(event_id=event_id)
        return {"event_id": event_id, **prior.result, "duplicate": True}
    return {"event_id": event_id, **result}


def daily_for(date) -> DailyChallenge:
    existing = DailyChallenge.objects.select_related("puzzle").filter(challenge_date=date).first()
    if existing:
        return existing
    p = engine.daily_puzzle(date.isoformat())
    puzzle, _ = Puzzle.objects.get_or_create(
        puzzle_id=p["id"], defaults={"seed": p["seed"], "graph_json": p, "difficulty": "daily",
                                     "difficulty_score": p["score"]})
    ch, _ = DailyChallenge.objects.get_or_create(challenge_date=date, defaults={
        "puzzle": puzzle, "reward": settings.COINS_PER_DAILY})
    return ch


def submit_daily(user, payload: dict) -> dict:
    today = timezone.now().date()
    ch = daily_for(today)
    if payload.get("date") not in (None, today.isoformat()):
        return {"status": "rejected", "reason": "challenge is closed"}
    route = payload.get("route")
    ok, reason = engine.validate_route(ch.puzzle.graph_json, route)
    if not ok:
        return {"status": "rejected", "reason": reason}
    ms = payload.get("completion_time_ms")
    bad = _check_timing(route, ms)
    if bad:
        return {"status": "rejected", "reason": bad}
    with transaction.atomic():
        att, created = ChallengeAttempt.objects.select_for_update().get_or_create(
            player=user, challenge=ch, defaults={"duration_ms": ms, "score": ms})
        if not created and ms < att.duration_ms:
            att.duration_ms = att.score = ms
            att.save()
    coins = ch.reward if credit(user, ch.reward, "daily_reward", f"daily:{today.isoformat()}") else 0
    return {"status": "accepted", "best_ms": att.duration_ms, "coins_awarded": coins,
            "rank": daily_rank(ch, att.duration_ms), "achievements": evaluate_achievements(user)}


def daily_rank(ch, duration_ms) -> int:
    return ChallengeAttempt.objects.filter(challenge=ch, duration_ms__lt=duration_ms).count() + 1


def standings(qs):
    """Rank players by stars desc, levels desc, then earliest last improvement (tie-break)."""
    return (qs.values("player_id", "player__profile__nickname", "player__profile__avatar")
            .annotate(stars=Sum("stars"), levels=Count("id"), last=Max("updated_at"))
            .order_by("-stars", "-levels", "last", "player_id"))


def wallet_balance(user) -> int:
    wallet, _ = Wallet.objects.get_or_create(player=user)
    return wallet.transactions.aggregate(s=Sum("amount"))["s"] or 0
