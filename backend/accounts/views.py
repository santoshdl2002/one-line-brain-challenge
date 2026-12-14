import secrets

from django.contrib.auth import get_user_model
from django.db import transaction
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.throttling import AnonRateThrottle

from .models import PlayerProfile
from .serializers import ProfileSerializer


def _auth_payload(profile):
    token, _ = Token.objects.get_or_create(user=profile.user)
    return {"token": token.key, "profile": ProfileSerializer(profile).data}


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AnonRateThrottle])
def guest(request):
    """Create or resume a guest identity bound to a client-generated device secret."""
    device_id = str(request.data.get("device_id", "")).strip()
    if not (16 <= len(device_id) <= 64):
        return Response({"error": {"code": "invalid", "message": "device_id (16-64 chars) required"}},
                        status=status.HTTP_400_BAD_REQUEST)
    profile = PlayerProfile.objects.select_related("user").filter(device_id=device_id).first()
    if profile is None:
        with transaction.atomic():
            user = get_user_model().objects.create_user(username=f"guest_{secrets.token_hex(6)}")
            user.set_unusable_password()
            user.save()
            nickname = str(request.data.get("nickname") or f"Player{user.id:05d}")[:24]
            profile = PlayerProfile.objects.create(user=user, device_id=device_id, nickname=nickname)
    return Response(_auth_payload(profile))


@api_view(["POST"])
@permission_classes([AllowAny])
def google(request):
    # Requires a Google OAuth client ID + google-auth token verification; planned for V1.1.
    return Response({"error": {"code": "not_implemented", "message": "Google sign-in is not configured yet"}},
                    status=status.HTTP_501_NOT_IMPLEMENTED)


@api_view(["POST"])
def refresh(request):
    """Rotate the API token."""
    Token.objects.filter(user=request.user).delete()
    return Response(_auth_payload(request.user.profile))


@api_view(["GET", "PATCH"])
def profile(request):
    prof = request.user.profile
    if request.method == "PATCH":
        ser = ProfileSerializer(prof, data=request.data, partial=True)
        ser.is_valid(raise_exception=True)
        ser.save()
    return Response(ProfileSerializer(prof).data)
