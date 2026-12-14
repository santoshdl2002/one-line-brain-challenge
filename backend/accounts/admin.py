from django.contrib import admin

from .models import PlayerProfile


@admin.register(PlayerProfile)
class PlayerProfileAdmin(admin.ModelAdmin):
    list_display = ("nickname", "user", "auth_provider", "xp", "created_at")
    search_fields = ("nickname", "user__username", "device_id")
