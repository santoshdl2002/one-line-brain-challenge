from django.urls import path

from . import views

urlpatterns = [
    path("progress/", views.progress),
    path("progress/complete/", views.progress_complete),
    path("progress/sync/", views.progress_sync),
    path("progress/summary/", views.progress_summary),
    path("daily/today/", views.daily_today),
    path("daily/submit/", views.daily_submit),
    path("daily/history/", views.daily_history),
    path("daily/leaderboard/", views.daily_leaderboard),
    path("leaderboards/global/", views.leaderboard_global),
    path("leaderboards/weekly/", views.leaderboard_weekly),
    path("leaderboards/friends/", views.leaderboard_friends),
    path("leaderboards/me/", views.leaderboard_me),
    path("wallet/", views.wallet),
    path("shop/products/", views.shop_products),
    path("purchases/verify/", views.purchase_verify),
    path("achievements/", views.achievements),
]
