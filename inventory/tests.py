from datetime import timedelta

from django.contrib.auth.models import User
from django.urls import reverse
from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from .models import BorrowingTransaction, Equipment, Reservation, UserProfile


class InventoryApiTests(APITestCase):
    def setUp(self):
        self.borrower = User.objects.create_user(username='borrower', password='testpass123')
        self.custodian = User.objects.create_user(username='custodian', password='testpass123')
        self.custodian_profile = UserProfile.objects.get(user=self.custodian)
        self.custodian_profile.role = 'custodian'
        self.custodian_profile.save()
        self.equipment = Equipment.objects.create(asset_code='TEST-001', name='Test Projector', category='Audio Visual', status='available', is_active=True)

    def authenticate(self, user):
        from rest_framework.authtoken.models import Token
        token, _ = Token.objects.get_or_create(user=user)
        self.client.credentials(HTTP_AUTHORIZATION=f'Token {token.key}')

    def test_borrower_can_create_reservation_without_conflict(self):
        self.authenticate(self.borrower)
        today = timezone.localdate()
        response = self.client.post('/api/reservations/', {'equipment': self.equipment.pk, 'start_date': today.isoformat(), 'expected_return': (today + timedelta(days=2)).isoformat(), 'purpose': 'Laboratory practical'})
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)

    def test_conflicting_reservation_is_rejected(self):
        today = timezone.localdate()
        Reservation.objects.create(borrower=self.borrower, equipment=self.equipment, start_date=today, expected_return=today + timedelta(days=2), purpose='Existing booking', status='approved')
        self.authenticate(self.borrower)
        response = self.client.post('/api/reservations/', {'equipment': self.equipment.pk, 'start_date': today.isoformat(), 'expected_return': (today + timedelta(days=1)).isoformat(), 'purpose': 'Conflict booking'})
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_custodian_can_approve_reservation(self):
        reservation = Reservation.objects.create(borrower=self.borrower, equipment=self.equipment, start_date=timezone.localdate(), expected_return=timezone.localdate() + timedelta(days=2), purpose='Review')
        self.authenticate(self.custodian)
        response = self.client.post(f'/api/reservations/{reservation.pk}/approve/', {'review_notes': 'Approved'})
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        reservation.refresh_from_db()
        self.assertEqual(reservation.status, 'approved')

    def test_role_navigation_is_restricted(self):
        admin = User.objects.create_superuser(username='nav_admin', email='nav_admin@example.com', password='Admin123!')
        staff = User.objects.create_user(username='nav_staff', password='Staff123!', is_staff=True)
        UserProfile.objects.update_or_create(user=staff, defaults={'role': 'custodian'})
        borrower = User.objects.create_user(username='nav_borrower', password='Borrower123!')

        admin_profile = getattr(admin, 'profile', None)
        if admin_profile:
            admin_profile.role = 'administrator'
            admin_profile.save()

        cases = (
            (admin, True, True, True),
            (staff, True, True, False),
            (borrower, False, False, False),
        )
        for user, dashboard_visible, issuance_visible, user_management_visible in cases:
            self.client.force_login(user)
            response = self.client.get('/inventory/')
            content = response.content.decode()
            self.assertEqual('Dashboard' in content, dashboard_visible)
            self.assertEqual('Issuance' in content, issuance_visible)
            self.assertEqual('User Management' in content, user_management_visible)

    def test_report_updates_overdue_transactions(self):
        reservation = Reservation.objects.create(borrower=self.borrower, equipment=self.equipment, start_date=timezone.localdate() - timedelta(days=5), expected_return=timezone.localdate() - timedelta(days=2), purpose='Past booking', status='approved')
        BorrowingTransaction.objects.create(reservation=reservation, borrower=self.borrower, equipment=self.equipment, issuance_date=timezone.now() - timedelta(days=5), expected_return=timezone.now() - timedelta(days=2), status='issued')
        self.authenticate(self.custodian)
        response = self.client.get('/api/reports/summary/')
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data['overdue'], 1)

    def test_public_borrower_registration_returns_token_and_profile(self):
        response = self.client.post('/api/auth/register/', {
            'first_name': 'Jane',
            'last_name': 'Doe',
            'username': 'janedoe',
            'email': 'janedoe@university.edu',
            'password': 'StrongPassword123!',
            'confirm_password': 'StrongPassword123!',
        })
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data['role'], 'borrower')
        self.assertEqual(response.data['username'], 'janedoe')
        self.assertIn('token', response.data)
        user = User.objects.get(username='janedoe')
        self.assertEqual(user.profile.role, 'borrower')

    def test_registration_rejects_mismatched_passwords_and_duplicates(self):
        mismatch = self.client.post('/api/auth/register/', {
            'first_name': 'Jane',
            'last_name': 'Doe',
            'username': 'janedoe2',
            'email': 'janedoe2@university.edu',
            'password': 'StrongPassword123!',
            'confirm_password': 'DifferentPassword123!',
        })
        self.assertEqual(mismatch.status_code, status.HTTP_400_BAD_REQUEST)

        duplicate = self.client.post('/api/auth/register/', {
            'first_name': 'Existing',
            'last_name': 'User',
            'username': 'borrower',
            'email': 'unique@university.edu',
            'password': 'StrongPassword123!',
            'confirm_password': 'StrongPassword123!',
        })
        self.assertEqual(duplicate.status_code, status.HTTP_400_BAD_REQUEST)

    def test_issuance_transactions_and_overdue_pages_render_records(self):
        today = timezone.localdate()
        reservation = Reservation.objects.create(
            borrower=self.borrower,
            equipment=self.equipment,
            start_date=today,
            expected_return=today + timedelta(days=1),
            purpose='Lab demo',
            status='approved',
        )
        BorrowingTransaction.objects.create(
            reservation=reservation,
            borrower=self.borrower,
            equipment=self.equipment,
            issuance_date=timezone.now(),
            expected_return=timezone.now() + timedelta(days=1),
            status='overdue',
        )
        self.client.force_login(self.custodian)
        for path in ('/issuance/', '/transactions/', '/overdue/'):
            response = self.client.get(path)
            self.assertEqual(response.status_code, 200)

    def test_custodian_can_verify_equipment_condition(self):
        self.authenticate(self.custodian)
        response = self.client.post(
            f'/api/equipment/{self.equipment.pk}/verify_condition/',
            {'condition': 'maintenance', 'remarks': 'Lens needs cleaning'},
        )
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.equipment.refresh_from_db()
        self.assertEqual(self.equipment.condition, 'maintenance')
        self.assertEqual(self.equipment.status, 'maintenance')

    def test_custodian_can_issue_walkin_without_reservation(self):
        self.authenticate(self.custodian)
        response = self.client.post('/api/transactions/issue/', {
            'equipment': self.equipment.pk,
            'borrower': self.borrower.pk,
            'expected_return': (timezone.localdate() + timedelta(days=2)).isoformat(),
            'initial_condition': 'good',
        })
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.equipment.refresh_from_db()
        self.assertEqual(self.equipment.status, 'borrowed')
