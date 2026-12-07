from django.utils import timezone

from .models import BorrowingTransaction, Reservation


def staff_notifications(request):
    if not getattr(request, 'user', None) or not request.user.is_authenticated:
        return {}
    profile = getattr(request.user, 'profile', None)
    role = 'administrator' if request.user.is_superuser else (profile.role if profile else 'borrower')
    if role == 'borrower':
        return {}
    today = timezone.localdate()
    return {
        'nav_pending_count': Reservation.objects.filter(status='pending').count(),
        'nav_overdue_count': BorrowingTransaction.objects.filter(status='overdue').count(),
        'nav_returns_today_count': BorrowingTransaction.objects.filter(
            status='issued', expected_return__date=today
        ).count(),
    }
