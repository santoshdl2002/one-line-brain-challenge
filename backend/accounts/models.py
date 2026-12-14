from django.conf import settings
from django.db import models


class PlayerProfile(models.Model):
    AUTH_GUEST, AUTH_GOOGLE = "guest", "google"
    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="profile")
    device_id = models.CharField(max_length=64, unique=True, null=True, blank=True)
    auth_provider = models.CharField(max_length=16, default=AUTH_GUEST)
    nickname = models.CharField(max_length=24, default="Player")
    avatar = models.CharField(max_length=32, default="brain")
    xp = models.PositiveIntegerField(default=0)
    preferences = models.JSONField(default=dict, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    @property
    def player_level(self) -> int:
        return 1 + self.xp // 500

    def __str__(self):
        return f"{self.nickname} ({self.user_id})"
