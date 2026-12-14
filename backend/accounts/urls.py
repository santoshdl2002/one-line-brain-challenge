from django.urls import path

from . import views

urlpatterns = [
    path("auth/guest/", views.guest),
    path("auth/google/", views.google),
    path("auth/refresh/", views.refresh),
    path("profile/", views.profile),
]
