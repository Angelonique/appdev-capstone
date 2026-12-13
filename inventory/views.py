import csv
from datetime import datetime
from io import BytesIO

import qrcode
from django.core.files.base import ContentFile

from django.contrib import messages
from django.contrib.auth import authenticate, login, logout
from django.contrib.auth.decorators import login_required, user_passes_test
from django.contrib.auth.models import User
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.db.models import Count
from django.http import HttpResponse
from django.shortcuts import get_object_or_404, redirect, render
from django.http import FileResponse
from django.utils import timezone

from .models import AuditLog, BorrowingTransaction, Equipment, Location, Reservation, UserProfile


def get_user_role(user):
    if user.is_superuser:
        return 'administrator'
    profile = getattr(user, 'profile', None)
    return profile.role if profile else 'borrower'


def login_view(request):
    if request.user.is_authenticated:
        return redirect_role_home(request.user)
    if request.method == 'POST':
        username = request.POST.get('username', '').strip()
        password = request.POST.get('password', '')
        user = authenticate(request, username=username, password=password)
        if user:
            login(request, user)
            return redirect_role_home(user)
        messages.error(request, 'Invalid username or password.')
    return render(request, 'inventory/login.html', {'auth_page': True})


def register_view(request):
    if request.user.is_authenticated:
        return redirect_role_home(request.user)
    if request.method == 'POST':
        username = request.POST.get('username', '').strip()
        email = request.POST.get('email', '').strip()
        first_name = request.POST.get('first_name', '').strip()
        last_name = request.POST.get('last_name', '').strip()
        password = request.POST.get('password', '')
        confirm_password = request.POST.get('confirm_password', '')
        if password != confirm_password:
            messages.error(request, 'Passwords do not match.')
        elif User.objects.filter(username=username).exists():
            messages.error(request, 'This username is already registered.')
        elif User.objects.filter(email=email).exists() and email:
            messages.error(request, 'This email is already registered.')
        else:
            try:
                validate_password(password)
                user = User.objects.create_user(username=username, email=email, password=password, first_name=first_name, last_name=last_name)
                UserProfile.objects.update_or_create(user=user, defaults={'role': 'borrower'})
                login(request, user)
                messages.success(request, 'Account created successfully.')
                return redirect('inventory')
            except ValidationError as error:
                messages.error(request, ' '.join(error.messages))
    return render(request, 'inventory/register.html', {'auth_page': True})


def staff_role_required(view):
    def test(user):
        return user.is_authenticated and get_user_role(user) in ('administrator', 'custodian')
    return user_passes_test(test, login_url='login')(view)


def administrator_role_required(view):
    def test(user):
        return user.is_authenticated and get_user_role(user) == 'administrator'
    return user_passes_test(test, login_url='login')(view)


def redirect_role_home(user):
    role = get_user_role(user)
    if role in ('administrator', 'custodian'):
        return redirect('dashboard')
    return redirect('inventory')


def logout_view(request):
    logout(request)
    return redirect('login')


def _month_series(months_back=None, year=None):
    today = timezone.localdate()
    if year is not None:
        months = [(year, m) for m in range(1, 13)]
    else:
        months = []
        y, m = today.year, today.month
        for _ in range(months_back or 6):
            months.append((y, m))
            m -= 1
            if m == 0:
                m = 12
                y -= 1
        months.reverse()

    issued_counts = {ym: 0 for ym in months}
    returned_counts = {ym: 0 for ym in months}

    for dt in BorrowingTransaction.objects.values_list('issuance_date', flat=True):
        if dt:
            local_dt = timezone.localtime(dt) if timezone.is_aware(dt) else dt
            key = (local_dt.year, local_dt.month)
            if key in issued_counts:
                issued_counts[key] += 1

    for dt in BorrowingTransaction.objects.filter(status='returned', actual_return__isnull=False).values_list('actual_return', flat=True):
        if dt:
            local_dt = timezone.localtime(dt) if timezone.is_aware(dt) else dt
            key = (local_dt.year, local_dt.month)
            if key in returned_counts:
                returned_counts[key] += 1

    month_names = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')
    first_active = next(
        (i for i, ym in enumerate(months) if issued_counts[ym] > 0 or returned_counts[ym] > 0),
        max(0, len(months) - 2),
    )
    if first_active == len(months) - 1 and len(months) >= 2:
        first_active = len(months) - 2
    active_months = months[first_active:]
    return {
        'labels': [month_names[m - 1] for _, m in active_months],
        'issued': [issued_counts[ym] for ym in active_months],
        'returned': [returned_counts[ym] for ym in active_months],
    }


@staff_role_required
def dashboard(request):
    today = timezone.localdate()
    pending_reservations = Reservation.objects.filter(status='pending')
    scheduled_releases = Reservation.objects.filter(status='approved')
    returns_today = BorrowingTransaction.objects.filter(status='issued', expected_return__date=today)
    overdue_items = BorrowingTransaction.objects.filter(status='overdue')
    maintenance_items = Equipment.objects.filter(status='maintenance')
    category_counts = list(Equipment.objects.values('category').annotate(total=Count('id')).order_by('-total'))
    borrowing_trends = {
        'six_months': _month_series(months_back=6),
        'this_year': _month_series(year=today.year),
    }

    return render(request, 'inventory/dashboard.html', {
        'page_title': 'Dashboard',
        'active_page': 'dashboard',
        'equipment_count': Equipment.objects.count(),
        'available_count': Equipment.objects.filter(status='available').count(),
        'borrowed_count': Equipment.objects.filter(status='borrowed').count(),
        'pending_count': pending_reservations.count(),
        'overdue_count': overdue_items.count(),
        'maintenance_count': maintenance_items.count(),
        'pending_reservation_count': pending_reservations.count(),
        'scheduled_release_count': scheduled_releases.count(),
        'returns_today_count': returns_today.count(),
        'category_counts': category_counts,
        'borrowing_trends': borrowing_trends,
        'recent_audit': AuditLog.objects.select_related('user').order_by('-timestamp')[:4],
    })


def module_page(request, page_title, active_page, **context):
    context.update({'page_title': page_title, 'active_page': active_page})
    return render(request, 'inventory/module.html', context)


@login_required(login_url='login')
def inventory_list(request):
    base_qs = Equipment.objects.select_related('location', 'department', 'custodian').all()
    equipment = base_qs
    query = request.GET.get('q', '').strip()
    status = request.GET.get('status', '')
    category = request.GET.get('category', '')
    if query:
        equipment = equipment.filter(name__icontains=query) | equipment.filter(asset_code__icontains=query) | equipment.filter(serial_number__icontains=query)
    if status:
        equipment = equipment.filter(status=status)
    if category:
        equipment = equipment.filter(category__icontains=category)
    return render(request, 'inventory/inventory_list.html', {
        'page_title': 'Equipment Inventory',
        'active_page': 'inventory',
        'records': equipment.order_by('name'),
        'categories': Equipment.objects.values_list('category', flat=True).distinct(),
        'status': status,
        'total_count': base_qs.count(),
        'available_count': base_qs.filter(status='available').count(),
        'borrowed_count': base_qs.filter(status='borrowed').count(),
        'maintenance_count': base_qs.filter(status='maintenance').count(),
    })


@staff_role_required
def equipment_add(request):
    if request.method == 'POST':
        fields = ('asset_code', 'name', 'category', 'serial_number', 'condition', 'status', 'manufacturer', 'model', 'description')
        missing = [field for field in ('asset_code', 'name', 'category') if not request.POST.get(field)]
        if missing:
            messages.error(request, 'Asset code, equipment name, and category are required.')
        else:
            equipment = Equipment(**{field: request.POST.get(field) for field in fields if field != 'manufacturer'})
            location_name = request.POST.get('location', '').strip()
            if location_name:
                equipment.location = Location.objects.filter(name__iexact=location_name).first() or Location.objects.create(name=location_name)
            equipment.save()
            messages.success(request, 'Equipment added successfully.')
            return redirect('inventory')
    return render(request, 'inventory/equipment_form.html', {'page_title': 'Add Equipment', 'active_page': 'inventory', 'equipment': None, 'locations': Location.objects.all()})


@staff_role_required
def equipment_edit(request, pk):
    equipment = get_object_or_404(Equipment, pk=pk)
    if request.method == 'POST':
        for field in ('asset_code', 'name', 'category', 'serial_number', 'condition', 'status', 'model', 'description'):
            setattr(equipment, field, request.POST.get(field, getattr(equipment, field)))
        location_name = request.POST.get('location', '').strip()
        equipment.location = Location.objects.filter(name__iexact=location_name).first() if location_name else None
        if location_name and equipment.location is None:
            equipment.location = Location.objects.create(name=location_name)
        equipment.save()
        messages.success(request, 'Equipment updated successfully.')
        return redirect('equipment_detail', pk=equipment.pk)
    return render(request, 'inventory/equipment_form.html', {'page_title': 'Edit Equipment', 'active_page': 'inventory', 'equipment': equipment, 'locations': Location.objects.all()})


@login_required(login_url='login')
def equipment_detail(request, pk):
    equipment = get_object_or_404(Equipment, pk=pk)
    return render(request, 'inventory/equipment_detail.html', {'page_title': equipment.name, 'active_page': 'inventory', 'equipment': equipment})


@staff_role_required
def export_inventory_csv(request):
    response = HttpResponse(content_type='text/csv')
    response['Content-Disposition'] = 'attachment; filename="equipment_inventory.csv"'
    writer = csv.writer(response)
    writer.writerow(['Asset Code', 'Name', 'Category', 'Serial Number', 'Condition', 'Status', 'Location'])
    for item in Equipment.objects.select_related('location'):
        writer.writerow([item.asset_code, item.name, item.category, item.serial_number, item.condition, item.status, item.location])
    return response


@login_required(login_url='login')
def reservations_list(request):
    records = Reservation.objects.select_related('borrower', 'equipment').all()
    query = request.GET.get('q', '').strip()
    status = request.GET.get('status', '')
    if query:
        records = records.filter(purpose__icontains=query) | records.filter(equipment__name__icontains=query)
    if status:
        records = records.filter(status=status)
    if get_user_role(request.user) == 'borrower':
        records = records.filter(borrower=request.user)
    base_qs = Reservation.objects.select_related('borrower', 'equipment').all()
    if get_user_role(request.user) == 'borrower':
        base_qs = base_qs.filter(borrower=request.user)
    return render(request, 'inventory/reservations.html', {
        'page_title': 'Reservations',
        'active_page': 'reservations',
        'records': records.order_by('-requested_at'),
        'status': status,
        'total_count': base_qs.count(),
        'pending_count': base_qs.filter(status='pending').count(),
        'approved_count': base_qs.filter(status='approved').count(),
        'completed_count': base_qs.filter(status='completed').count(),
    })


@login_required(login_url='login')
def transactions_list(request):
    base_qs = BorrowingTransaction.objects.select_related('borrower', 'equipment').all()
    if get_user_role(request.user) == 'borrower':
        base_qs = base_qs.filter(borrower=request.user)
    status_filter = request.GET.get('status', '')
    records = base_qs.filter(status=status_filter) if status_filter else base_qs
    return render(request, 'inventory/transactions.html', {
        'page_title': 'Borrowing Transactions',
        'active_page': 'transactions',
        'records': records.order_by('-issuance_date'),
        'status': status_filter,
        'total_count': base_qs.count(),
        'issued_count': base_qs.filter(status='issued').count(),
        'overdue_count': base_qs.filter(status='overdue').count(),
        'returned_count': base_qs.filter(status='returned').count(),
    })


@staff_role_required
def issuance_list(request):
    view_mode = request.GET.get('view', 'issue')
    active_tx_reservation_ids = BorrowingTransaction.objects.filter(
        status__in=('issued', 'overdue'),
        reservation__isnull=False,
    ).values_list('reservation_id', flat=True)
    approved_reservations = (
        Reservation.objects.filter(status='approved')
        .exclude(pk__in=active_tx_reservation_ids)
        .select_related('borrower', 'equipment')
        .order_by('start_date')
    )
    active_transactions = (
        BorrowingTransaction.objects.filter(status__in=('issued', 'overdue'))
        .select_related('borrower', 'equipment', 'reservation')
        .order_by('expected_return')
    )
    return render(request, 'inventory/issuance.html', {
        'page_title': 'Issuance & Returns',
        'active_page': 'issuance',
        'view_mode': view_mode,
        'approved_reservations': approved_reservations,
        'active_transactions': active_transactions,
        'condition_choices': Equipment.CONDITION_CHOICES,
    })


@staff_role_required
def issue_reservation(request, pk):
    if request.method != 'POST':
        return redirect('issuance')
    reservation = get_object_or_404(Reservation.objects.select_related('equipment', 'borrower'), pk=pk, status='approved')
    initial_condition = request.POST.get('initial_condition', reservation.equipment.condition or 'good')
    expected_return = timezone.make_aware(datetime.combine(reservation.expected_return, datetime.min.time()))
    transaction = BorrowingTransaction.objects.create(
        reservation=reservation,
        borrower=reservation.borrower,
        equipment=reservation.equipment,
        issuance_date=timezone.now(),
        expected_return=expected_return,
    )
    reservation.equipment.status = 'borrowed'
    reservation.equipment.condition = initial_condition
    reservation.equipment.save(update_fields=['status', 'condition'])
    AuditLog.objects.create(
        user=request.user,
        action='Equipment issued',
        module='Issuance',
        record_id=str(transaction.pk),
        description=f'{reservation.equipment.name} issued to {reservation.borrower.username}',
    )
    messages.success(request, f'{reservation.equipment.name} issued to {reservation.borrower.get_full_name() or reservation.borrower.username}.')
    return redirect('issuance')


@staff_role_required
def return_transaction(request, pk):
    if request.method != 'POST':
        return redirect('/issuance/?view=returns')
    transaction = get_object_or_404(BorrowingTransaction.objects.select_related('equipment', 'borrower', 'reservation'), pk=pk)
    if transaction.status in ('returned', 'cancelled'):
        messages.error(request, 'This transaction is already closed.')
        return redirect('/issuance/?view=returns')
    returned_condition = request.POST.get('returned_condition', 'good')
    remarks = request.POST.get('remarks', '').strip()
    transaction.actual_return = timezone.now()
    transaction.status = 'returned'
    transaction.save(update_fields=['actual_return', 'status'])
    transaction.equipment.status = 'maintenance' if returned_condition in ('damaged', 'maintenance') else 'available'
    transaction.equipment.condition = returned_condition
    transaction.equipment.save(update_fields=['status', 'condition'])
    if transaction.reservation:
        transaction.reservation.status = 'completed'
        transaction.reservation.save(update_fields=['status'])
    AuditLog.objects.create(
        user=request.user,
        action='Equipment returned',
        module='Returns',
        record_id=str(transaction.pk),
        description=remarks or f'{transaction.equipment.name} returned ({returned_condition})',
    )
    messages.success(request, f'{transaction.equipment.name} marked as returned.')
    return redirect('/issuance/?view=returns')


@staff_role_required
def reservation_action(request, pk, action):
    if request.method != 'POST':
        return redirect('reservations')
    reservation = get_object_or_404(Reservation, pk=pk)
    if action not in ('approve', 'reject', 'cancel'):
        messages.error(request, 'Invalid reservation action.')
    else:
        reservation.status = {'approve': 'approved', 'reject': 'rejected', 'cancel': 'cancelled'}[action]
        reservation.review_notes = request.POST.get('review_notes', '')
        reservation.save()
        AuditLog.objects.create(user=request.user if request.user.is_authenticated else None, action=f'Reservation {reservation.status}', module='Reservations', record_id=str(reservation.pk), description=f'Reservation for {reservation.equipment.name}')
        messages.success(request, f'Reservation {reservation.status} successfully.')
    return redirect('reservations')


@staff_role_required
def overdue_list(request):
    records = BorrowingTransaction.objects.filter(status='overdue').select_related('borrower', 'equipment').order_by('expected_return')
    return render(request, 'inventory/overdue.html', {
        'page_title': 'Overdue Equipment',
        'active_page': 'overdue',
        'records': records,
        'condition_choices': Equipment.CONDITION_CHOICES,
    })


@staff_role_required
def qr_codes(request):
    return render(request, 'inventory/qr_codes.html', {'page_title': 'QR Code Management', 'active_page': 'qr', 'records': Equipment.objects.filter(is_active=True).select_related('location')})


@staff_role_required
def generate_equipment_qr(request, pk):
    equipment = get_object_or_404(Equipment, pk=pk)
    if request.method != 'POST':
        return redirect('equipment_detail', pk=equipment.pk)
    image = qrcode.make(equipment.qr_payload())
    buffer = BytesIO()
    image.save(buffer, format='PNG')
    equipment.qr_code.save(f'{equipment.asset_code}.png', ContentFile(buffer.getvalue()), save=True)
    AuditLog.objects.create(user=request.user if request.user.is_authenticated else None, action='QR code generated', module='QR Codes', record_id=str(equipment.pk), description=equipment.asset_code)
    messages.success(request, 'QR code generated successfully.')
    return redirect('equipment_detail', pk=equipment.pk)


@login_required(login_url='login')
def download_equipment_qr(request, pk):
    equipment = get_object_or_404(Equipment, pk=pk)
    if not equipment.qr_code:
        return redirect('equipment_detail', pk=equipment.pk)
    return FileResponse(equipment.qr_code.open('rb'), as_attachment=True, filename=f'{equipment.asset_code}-qr.png')


@staff_role_required
def reports(request):
    total_equipment = Equipment.objects.count()
    active_equipment = Equipment.objects.filter(is_active=True).count()
    available_count = Equipment.objects.filter(status='available').count()
    reserved_count = Equipment.objects.filter(status='reserved').count()
    borrowed_count = Equipment.objects.filter(status='borrowed').count()
    maintenance_count = Equipment.objects.filter(status='maintenance').count()
    inactive_count = Equipment.objects.filter(status='inactive').count()

    def pct(count):
        return round((count / total_equipment) * 100) if total_equipment else 0

    balance_rows = [
        {'key': 'available', 'label': 'Available', 'count': available_count, 'percent': pct(available_count)},
        {'key': 'reserved', 'label': 'Reserved', 'count': reserved_count, 'percent': pct(reserved_count)},
        {'key': 'borrowed', 'label': 'Borrowed', 'count': borrowed_count, 'percent': pct(borrowed_count)},
        {'key': 'maintenance', 'label': 'Under Maintenance', 'count': maintenance_count, 'percent': pct(maintenance_count)},
        {'key': 'inactive', 'label': 'Inactive', 'count': inactive_count, 'percent': pct(inactive_count)},
    ]

    total_transactions = BorrowingTransaction.objects.count()
    active_transactions = BorrowingTransaction.objects.filter(status__in=('issued', 'overdue')).count()
    returned_transactions = BorrowingTransaction.objects.filter(status='returned').count()
    utilization_rate = round((borrowed_count / active_equipment) * 100) if active_equipment else 0

    top_utilized = (
        Equipment.objects.annotate(borrow_count=Count('borrowingtransaction'))
        .filter(borrow_count__gt=0)
        .order_by('-borrow_count', 'name')[:6]
    )
    recent_transactions = BorrowingTransaction.objects.select_related('borrower', 'equipment').order_by('-issuance_date')[:8]
    overdue_items = BorrowingTransaction.objects.filter(status='overdue').select_related('borrower', 'equipment').order_by('expected_return')

    return render(request, 'inventory/reports.html', {
        'page_title': 'Reports & Analytics',
        'active_page': 'reports',
        'total_equipment': total_equipment,
        'active_equipment': active_equipment,
        'available_count': available_count,
        'borrowed_count': borrowed_count,
        'balance_rows': balance_rows,
        'total_transactions': total_transactions,
        'active_transactions': active_transactions,
        'returned_transactions': returned_transactions,
        'utilization_rate': utilization_rate,
        'top_utilized': top_utilized,
        'recent_transactions': recent_transactions,
        'overdue_items': overdue_items,
        'overdue_count': overdue_items.count(),
    })


def mobile_download_page(request):
    return render(request, 'inventory/mobile_download.html')


def download_apk(request):
    from django.conf import settings
    apk_path = settings.BASE_DIR / 'flutter_app' / 'build' / 'app' / 'outputs' / 'flutter-apk' / 'app-release.apk'
    if not apk_path.exists():
        return HttpResponse('APK file not found. Run "flutter build apk --release" first.', status=404)
    return FileResponse(apk_path.open('rb'), as_attachment=True, filename='UniEquip.apk')


@administrator_role_required
def users_list(request):
    return module_page(request, 'User Management', 'users', records=User.objects.all())


def mobile_download_page(request):
    return render(request, 'inventory/mobile_download.html')


def download_apk(request):
    from django.conf import settings
    apk_path = settings.BASE_DIR / 'flutter_app' / 'build' / 'app' / 'outputs' / 'flutter-apk' / 'app-release.apk'
    if not apk_path.exists():
        return HttpResponse('APK file not found. Run "flutter build apk --release" first.', status=404)
    return FileResponse(apk_path.open('rb'), as_attachment=True, filename='UniEquip.apk')


@administrator_role_required
def audit_logs(request):
    return module_page(request, 'Audit Logs', 'audit', records=AuditLog.objects.select_related('user').all())


def mobile_download_page(request):
    return render(request, 'inventory/mobile_download.html')


def download_apk(request):
    from django.conf import settings
    apk_path = settings.BASE_DIR / 'flutter_app' / 'build' / 'app' / 'outputs' / 'flutter-apk' / 'app-release.apk'
    if not apk_path.exists():
        return HttpResponse('APK file not found. Run "flutter build apk --release" first.', status=404)
    return FileResponse(apk_path.open('rb'), as_attachment=True, filename='UniEquip.apk')


@administrator_role_required
def settings_page(request):
    if request.method == 'POST':
        messages.success(request, 'System settings saved successfully.')
        return redirect('settings')
    return module_page(request, 'Settings', 'settings')


def forgot_password_view(request):
    import logging
    import random
    from django.conf import settings
    from django.core.mail import send_mail
    from .models import PasswordResetCode

    if request.user.is_authenticated:
        return redirect_role_home(request.user)

    step = 'email'
    email = ''
    code = ''
    locked = False

    if request.method == 'POST':
        action_step = request.POST.get('step', 'email')
        email = request.POST.get('email', '').strip()

        if action_step == 'email':
            user = User.objects.filter(email__iexact=email, is_active=True).first()
            if not user:
                messages.error(request, 'No active account found with that email.')
            else:
                generated = f'{random.randint(0, 999999):06d}'
                try:
                    sent = send_mail(
                        'UniEquip Password Reset Code',
                        f'Your UniEquip password reset code is: {generated}',
                        settings.DEFAULT_FROM_EMAIL,
                        [user.email],
                        fail_silently=False,
                    )
                except Exception:
                    logging.getLogger(__name__).exception('Password reset email delivery failed')
                    sent = 0
                if sent:
                    PasswordResetCode.objects.filter(user=user, is_active=True).update(is_active=False)
                    PasswordResetCode.objects.create(user=user, code=generated)
                    messages.success(request, 'Verification code sent to your email.')
                    step = 'verify'
                else:
                    messages.error(request, 'Could not send the reset code. Email delivery is not configured or is temporarily unavailable.')

        elif action_step == 'verify':
            code = request.POST.get('code', '').strip()
            user = User.objects.filter(email__iexact=email, is_active=True).first()
            reset_obj = PasswordResetCode.objects.filter(user=user, is_active=True).order_by('-created_at').first() if user else None
            if not reset_obj:
                messages.error(request, 'No active code. Please send a new code to your email.')
                step = 'verify'
                locked = True
            elif reset_obj.code != code:
                reset_obj.attempts += 1
                if reset_obj.attempts >= 3:
                    reset_obj.is_active = False
                    reset_obj.save(update_fields=['attempts', 'is_active'])
                    messages.error(request, '3 wrong attempts. This code is now disabled. Please send a new code to your email.')
                    locked = True
                else:
                    reset_obj.save(update_fields=['attempts'])
                    messages.error(request, f'Code does not match. {3 - reset_obj.attempts} attempt(s) remaining.')
                step = 'verify'
            else:
                messages.success(request, 'Code verified. Enter your new password.')
                step = 'reset'

        elif action_step == 'reset':
            code = request.POST.get('code', '').strip()
            new_password = request.POST.get('new_password', '')
            confirm_password = request.POST.get('confirm_password', '')
            user = User.objects.filter(email__iexact=email, is_active=True).first()
            reset_obj = PasswordResetCode.objects.filter(user=user, is_active=True, code=code).order_by('-created_at').first() if user else None
            if new_password != confirm_password:
                messages.error(request, 'Passwords do not match.')
                step = 'reset'
            elif not reset_obj:
                messages.error(request, 'Invalid or expired reset code. Please request a new code.')
                step = 'email'
            else:
                try:
                    validate_password(new_password, user)
                    user.set_password(new_password)
                    user.save(update_fields=['password'])
                    reset_obj.is_active = False
                    reset_obj.save(update_fields=['is_active'])
                    messages.success(request, f'Password changed for {user.username}. You can now sign in.')
                    return redirect('login')
                except ValidationError as error:
                    messages.error(request, ' '.join(error.messages))
                    step = 'reset'

    return render(request, 'inventory/forgot_password.html', {
        'auth_page': True,
        'step': step,
        'email': email,
        'code': code,
        'locked': locked,
    })
