from django.contrib import admin

from .models import (ChallengeAttempt, DailyChallenge, PlayerAchievement, PlayerProgress, Purchase, SyncEvent,
                     Wallet, WalletTransaction)


@admin.register(DailyChallenge)
class DailyChallengeAdmin(admin.ModelAdmin):
    list_display = ("challenge_date", "puzzle", "reward", "active")


@admin.register(SyncEvent)
class SyncEventAdmin(admin.ModelAdmin):
    list_display = ("event_id", "player", "event_type", "status", "received_at")
    list_filter = ("status", "event_type")
    search_fields = ("event_id",)


@admin.register(WalletTransaction)
class WalletTransactionAdmin(admin.ModelAdmin):
    list_display = ("wallet", "amount", "type", "idempotency_key", "created_at")

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


for m in (PlayerProgress, ChallengeAttempt, Wallet, PlayerAchievement, Purchase):
    admin.site.register(m)
