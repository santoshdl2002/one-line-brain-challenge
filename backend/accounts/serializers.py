from rest_framework import serializers

from .models import PlayerProfile


class ProfileSerializer(serializers.ModelSerializer):
    player_level = serializers.IntegerField(read_only=True)
    player_id = serializers.IntegerField(source="user_id", read_only=True)

    class Meta:
        model = PlayerProfile
        fields = ["player_id", "nickname", "avatar", "xp", "player_level", "preferences", "auth_provider", "created_at"]
        read_only_fields = ["xp", "auth_provider", "created_at"]

    def validate_nickname(self, value):
        value = value.strip()
        if len(value) < 2:
            raise serializers.ValidationError("Nickname must be at least 2 characters.")
        return value
