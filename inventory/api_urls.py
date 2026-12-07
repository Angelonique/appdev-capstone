from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .api import (BorrowingTransactionViewSet, EquipmentViewSet, LoginView,
                  NotificationViewSet, RegisterView, ReservationViewSet, ReportView)

router = DefaultRouter()
router.register('equipment', EquipmentViewSet, basename='equipment')
router.register('reservations', ReservationViewSet, basename='reservation')
router.register('transactions', BorrowingTransactionViewSet, basename='transaction')
router.register('notifications', NotificationViewSet, basename='notification')

urlpatterns = [
    path('auth/login/', LoginView.as_view(), name='api-login'),
    path('auth/register/', RegisterView.as_view(), name='api-register'),
    path('reports/summary/', ReportView.as_view(), name='api-reports'),
    path('', include(router.urls)),
]
