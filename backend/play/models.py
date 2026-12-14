from django.conf import settings
from django.db import models

from puzzles.models import GameLevel, Puzzle

User = settings.AUTH_USER_MODEL


class PlayerProgress(models.Model):
    player = models.ForeignKey(User, on_delete=models.CASCADE, related_name="progress")
    level = models.ForeignKey(GameLevel, on_delete=models.CASCADE, related_name="+")
    completed = models.BooleanField(default=True)
    stars = models.PositiveSmallIntegerField(default=0)
    best_time_ms = models.PositiveIntegerField(null=True)
    first_completed_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["player", "level"], name="uniq_player_level")]
        indexes = [models.Index(fields=["player", "level"]), models.Index(fields=["first_completed_at"])]


class SyncEvent(models.Model):
    ACCEPTED, REJECTED = "accepted", "rejected"
    event_id = models.CharField(max_length=64, unique=True)
    player = models.ForeignKey(User, on_delete=models.CASCADE, related_name="sync_events")
    event_type = models.CharField(max_length=32)
    payload = models.JSONField()
    status = models.CharField(max_length=16)
    result = models.JSONField(default=dict)
    received_at = models.DateTimeField(auto_now_add=True)


class DailyChallenge(models.Model):
    challenge_date = models.DateField(unique=True)
    puzzle = models.ForeignKey(Puzzle, on_delete=models.PROTECT)
    timezone = models.CharField(max_length=32, default="UTC")
    reward = models.PositiveIntegerField(default=25)
    active = models.BooleanField(default=True)

    def __str__(self):
        return f"Daily {self.challenge_date}"


class ChallengeAttempt(models.Model):
    player = models.ForeignKey(User, on_delete=models.CASCADE, related_name="daily_attempts")
    challenge = models.ForeignKey(DailyChallenge, on_delete=models.CASCADE, related_name="attempts")
    duration_ms = models.PositiveIntegerField()
    score = models.PositiveIntegerField()
    submitted_at = models.DateTimeField(auto_now=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["player", "challenge"], name="uniq_player_challenge")]
        indexes = [models.Index(fields=["challenge", "duration_ms"])]


class Wallet(models.Model):
    player = models.OneToOneField(User, on_delete=models.CASCADE, related_name="wallet")
    cached_balance = models.IntegerField(default=0)  # ledger (WalletTransaction) is authoritative


class WalletTransaction(models.Model):
    """Append-only ledger. Never update or delete rows."""
    wallet = models.ForeignKey(Wallet, on_delete=models.PROTECT, related_name="transactions")
    amount = models.IntegerField()
    type = models.CharField(max_length=32)
    reference = models.CharField(max_length=64, blank=True)
    idempotency_key = models.CharField(max_length=96)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["wallet", "idempotency_key"], name="uniq_wallet_idem")]

    def save(self, *args, **kwargs):
        if self.pk:
            raise ValueError("wallet transactions are append-only")
        super().save(*args, **kwargs)


class PlayerAchievement(models.Model):
    player = models.ForeignKey(User, on_delete=models.CASCADE, related_name="achievements")
    code = models.CharField(max_length=32)
    unlocked_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [models.UniqueConstraint(fields=["player", "code"], name="uniq_player_achievement")]


class Purchase(models.Model):
    player = models.ForeignKey(User, on_delete=models.CASCADE, related_name="purchases")
    product = models.CharField(max_length=32)
    store = models.CharField(max_length=16, default="google_play")
    transaction_id = models.CharField(max_length=128, unique=True)
    status = models.CharField(max_length=16, default="pending")
    verified_at = models.DateTimeField(null=True, blank=True)
