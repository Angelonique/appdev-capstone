from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .api import (BorrowingTransactionViewSet, EquipmentViewSet,
                  ForgotPasswordResetView, ForgotPasswordSendView,
                  ForgotPasswordVerifyView, LoginView, NotificationViewSet,
                  RegisterView, ReservationViewSet, ReportView)

router = DefaultRouter()
router.register('equipment', EquipmentViewSet, basename='equipment')
router.register('reservations', ReservationViewSet, basename='reservation')
router.register('transactions', BorrowingTransactionViewSet, basename='transaction')
router.register('notifications', NotificationViewSet, basename='notification')

urlpatterns = [
    path('auth/login/', LoginView.as_view(), name='api-login'),
    path('auth/register/', RegisterView.as_view(), name='api-register'),
    path('auth/forgot-password/send/', ForgotPasswordSendView.as_view(), name='api-forgot-send'),
    path('auth/forgot-password/verify/', ForgotPasswordVerifyView.as_view(), name='api-forgot-verify'),
    path('auth/forgot-password/reset/', ForgotPasswordResetView.as_view(), name='api-forgot-reset'),
    path('reports/summary/', ReportView.as_view(), name='api-reports'),
    path('', include(router.urls)),
]
