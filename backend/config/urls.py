from django.contrib import admin
from django.http import JsonResponse
from django.urls import include, path

urlpatterns = [
    path("admin/", admin.site.urls),
    path("health/", lambda r: JsonResponse({"status": "ok"})),
    path("api/v1/", include("accounts.urls")),
    path("api/v1/", include("puzzles.urls")),
    path("api/v1/", include("play.urls")),
]
