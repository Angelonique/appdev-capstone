from django.shortcuts import redirect
from django.urls import path

from . import views

urlpatterns = [
    path('login/', views.login_view, name='login'),
    path('forgot-password/', views.forgot_password_view, name='forgot_password'),
    path('register/', views.register_view, name='register'),
    path('logout/', views.logout_view, name='logout'),
    path('', views.dashboard, name='dashboard'),
    path('inventory/', views.inventory_list, name='inventory'),
    path('inventory/add/', views.equipment_add, name='equipment_add'),
    path('inventory/<int:pk>/', views.equipment_detail, name='equipment_detail'),
    path('inventory/<int:pk>/edit/', views.equipment_edit, name='equipment_edit'),
    path('inventory/export/', views.export_inventory_csv, name='inventory_export'),
    path('inventory/<int:pk>/qr/generate/', views.generate_equipment_qr, name='equipment_qr_generate'),
    path('inventory/<int:pk>/qr/download/', views.download_equipment_qr, name='equipment_qr_download'),
    path('reservations/', views.reservations_list, name='reservations'),
    path('reservations/<int:pk>/<str:action>/', views.reservation_action, name='reservation_action'),
    path('transactions/', views.transactions_list, name='transactions'),
    path('issuance/', views.issuance_list, name='issuance'),
    path('issuance/issue/<int:pk>/', views.issue_reservation, name='issue_reservation'),
    path('issuance/return/<int:pk>/', views.return_transaction, name='return_transaction'),
    path('overdue/', views.overdue_list, name='overdue'),
    path('qr-codes/', views.qr_codes, name='qr_codes'),
    path('reports/', views.reports, name='reports'),
    path('users/', views.users_list, name='users'),
    path('users/add/', lambda request: redirect('admin:auth_user_add'), name='user_add'),
    path('audit-logs/', views.audit_logs, name='audit_logs'),
    path('mobile-app/', views.mobile_download_page, name='mobile_download'),
    path('download-apk/', views.download_apk, name='download_apk'),
]
