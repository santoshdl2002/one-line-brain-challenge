from django.urls import path

from . import views

urlpatterns = [
    path("worlds/", views.worlds),
    path("worlds/<int:number>/levels/", views.world_levels),
    path("levels/<int:number>/", views.level_detail),
    path("puzzles/<str:puzzle_id>/", views.puzzle_detail),
]
