from datetime import datetime

import qrcode
from django.core.files.base import ContentFile
from django.db.models import Count, Q
from django.utils import timezone
from django_filters.rest_framework import DjangoFilterBackend
from rest_framework import filters, status, viewsets
from rest_framework.authtoken.models import Token
from rest_framework.decorators import action
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from drf_spectacular.utils import extend_schema

from .models import AuditLog, BorrowingTransaction, ConditionHistory, Equipment, Notification, Reservation
from .permissions import IsCustodianOrAdministrator, role_name
from .serializers import (BorrowingTransactionSerializer, ConditionHistorySerializer,
                          EquipmentSerializer, LoginSerializer, NotificationSerializer,
                          RegisterSerializer, ReportSerializer, ReservationSerializer)


@extend_schema(request=LoginSerializer, responses={200: LoginSerializer})
class LoginView(APIView):
    serializer_class = LoginSerializer
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        from django.contrib.auth import authenticate
        user = authenticate(username=request.data.get('username'), password=request.data.get('password'))
        if not user:
            return Response({'detail': 'Invalid credentials.'}, status=status.HTTP_401_UNAUTHORIZED)
        token, _ = Token.objects.get_or_create(user=user)
        return Response({'token': token.key, 'user_id': user.id, 'role': role_name(user), 'username': user.username})


@extend_schema(request=RegisterSerializer, responses={201: LoginSerializer})
class RegisterView(APIView):
    serializer_class = RegisterSerializer
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        token, _ = Token.objects.get_or_create(user=user)
        return Response(
            {'token': token.key, 'user_id': user.id, 'role': role_name(user), 'username': user.username},
            status=status.HTTP_201_CREATED,
        )


class EquipmentViewSet(viewsets.ModelViewSet):
    queryset = Equipment.objects.select_related('location', 'department', 'custodian').filter(is_active=True)
    serializer_class = EquipmentSerializer
    permission_classes = [IsAuthenticated]
    filter_backends = [DjangoFilterBackend, filters.SearchFilter, filters.OrderingFilter]
    filterset_fields = ['category', 'condition', 'status', 'location', 'department']
    search_fields = ['name', 'asset_code', 'serial_number', 'manufacturer', 'model']
    ordering_fields = ['name', 'asset_code', 'created_at']

    @action(detail=False, methods=['get'], url_path='qr/(?P<asset_code>[^/.]+)')
    def qr_lookup(self, request, asset_code=None):
        try:
            equipment = Equipment.objects.get(asset_code=asset_code, is_active=True)
        except Equipment.DoesNotExist:
            return Response({'detail': 'Equipment not found.'}, status=status.HTTP_404_NOT_FOUND)
        return Response(EquipmentSerializer(equipment, context={'request': request}).data)

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def deactivate(self, request, pk=None):
        equipment = self.get_object()
        equipment.is_active = False
        equipment.status = 'inactive'
        equipment.save(update_fields=['is_active', 'status'])
        AuditLog.objects.create(user=request.user, action='Equipment deactivated', module='Inventory', record_id=str(equipment.pk), description=equipment.name)
        return Response(EquipmentSerializer(equipment, context={'request': request}).data)

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def generate_qr(self, request, pk=None):
        equipment = self.get_object()
        image = qrcode.make(equipment.qr_payload())
        from io import BytesIO
        buffer = BytesIO()
        image.save(buffer, format='PNG')
        equipment.qr_code.save(f'{equipment.asset_code}.png', ContentFile(buffer.getvalue()), save=True)
        return Response(EquipmentSerializer(equipment, context={'request': request}).data)

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def verify_condition(self, request, pk=None):
        equipment = self.get_object()
        valid_conditions = {choice[0] for choice in Equipment.CONDITION_CHOICES}
        condition = request.data.get('condition', equipment.condition)
        if condition not in valid_conditions:
            return Response({'detail': 'Invalid condition value.'}, status=status.HTTP_400_BAD_REQUEST)
        remarks = request.data.get('remarks', '').strip()
        equipment.condition = condition
        update_fields = ['condition']
        if condition in ('damaged', 'maintenance') and equipment.status == 'available':
            equipment.status = 'maintenance'
            update_fields.append('status')
        elif condition in ('excellent', 'good', 'fair') and equipment.status == 'maintenance':
            equipment.status = 'available'
            update_fields.append('status')
        equipment.save(update_fields=update_fields)
        ConditionHistory.objects.create(
            equipment=equipment,
            condition=condition,
            remarks=remarks or 'Condition verified by custodian',
            recorded_by=request.user,
        )
        AuditLog.objects.create(
            user=request.user,
            action='Condition verified',
            module='Inventory',
            record_id=str(equipment.pk),
            description=f'{equipment.asset_code}: {condition}',
        )
        return Response(EquipmentSerializer(equipment, context={'request': request}).data)


class ReservationViewSet(viewsets.ModelViewSet):
    queryset = Reservation.objects.select_related('borrower', 'equipment').all()
    serializer_class = ReservationSerializer
    permission_classes = [IsAuthenticated]
    filter_backends = [DjangoFilterBackend, filters.SearchFilter, filters.OrderingFilter]
    filterset_fields = ['status', 'equipment', 'borrower']
    search_fields = ['purpose', 'equipment__name', 'equipment__asset_code']

    def get_queryset(self):
        queryset = super().get_queryset()
        if role_name(self.request.user) == 'borrower':
            return queryset.filter(borrower=self.request.user)
        return queryset

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def approve(self, request, pk=None):
        reservation = self.get_object()
        if reservation.status != 'pending':
            return Response({'detail': 'Only pending reservations can be approved.'}, status=status.HTTP_400_BAD_REQUEST)
        reservation.status = 'approved'
        reservation.review_notes = request.data.get('review_notes', '')
        reservation.save()
        Notification.objects.create(recipient=reservation.borrower, title='Reservation approved', message=f'Your reservation for {reservation.equipment.name} was approved.')
        AuditLog.objects.create(user=request.user, action='Reservation approved', module='Reservations', record_id=str(reservation.pk), description=reservation.purpose)
        return Response(ReservationSerializer(reservation).data)

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def reject(self, request, pk=None):
        reservation = self.get_object()
        reservation.status = 'rejected'
        reservation.review_notes = request.data.get('review_notes', '')
        reservation.save()
        Notification.objects.create(recipient=reservation.borrower, title='Reservation rejected', message=f'Your reservation for {reservation.equipment.name} was rejected.')
        AuditLog.objects.create(user=request.user, action='Reservation rejected', module='Reservations', record_id=str(reservation.pk), description=reservation.purpose)
        return Response(ReservationSerializer(reservation).data)


class BorrowingTransactionViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = BorrowingTransaction.objects.select_related('borrower', 'equipment', 'reservation').all()
    serializer_class = BorrowingTransactionSerializer
    permission_classes = [IsAuthenticated]
    filter_backends = [DjangoFilterBackend, filters.SearchFilter, filters.OrderingFilter]
    filterset_fields = ['status', 'equipment', 'borrower']

    def get_queryset(self):
        queryset = super().get_queryset()
        if role_name(self.request.user) == 'borrower':
            return queryset.filter(borrower=self.request.user)
        return queryset

    @action(detail=False, methods=['get'], permission_classes=[IsCustodianOrAdministrator])
    def borrowers(self, request):
        from django.contrib.auth import get_user_model
        users = (
            get_user_model()
            .objects.filter(is_active=True)
            .select_related('profile')
            .order_by('first_name', 'last_name', 'username')
        )
        search = request.query_params.get('search', '').strip()
        if search:
            users = users.filter(
                Q(username__icontains=search)
                | Q(first_name__icontains=search)
                | Q(last_name__icontains=search)
                | Q(email__icontains=search)
            )
        data = [
            {
                'id': u.id,
                'username': u.username,
                'first_name': u.first_name,
                'last_name': u.last_name,
                'email': u.email,
                'role': role_name(u),
            }
            for u in users[:100]
        ]
        return Response(data)

    @action(detail=False, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def issue(self, request):
        reservation_id = request.data.get('reservation')
        initial_condition = request.data.get('initial_condition', 'good')
        if reservation_id:
            try:
                reservation = Reservation.objects.select_related('equipment', 'borrower').get(pk=reservation_id, status='approved')
            except Reservation.DoesNotExist:
                return Response({'detail': 'Approved reservation not found.'}, status=status.HTTP_404_NOT_FOUND)
            expected_return = timezone.make_aware(datetime.combine(reservation.expected_return, datetime.min.time()))
            transaction = BorrowingTransaction.objects.create(reservation=reservation, borrower=reservation.borrower, equipment=reservation.equipment, issuance_date=timezone.now(), expected_return=expected_return)
            reservation.equipment.status = 'borrowed'
            reservation.equipment.save(update_fields=['status'])
            ConditionHistory.objects.create(equipment=reservation.equipment, condition=initial_condition, remarks='Initial issuance condition', recorded_by=request.user)
            AuditLog.objects.create(user=request.user, action='Equipment issued', module='Issuance', record_id=str(transaction.pk), description=reservation.equipment.name)
            return Response(BorrowingTransactionSerializer(transaction).data, status=status.HTTP_201_CREATED)

        # Walk-in issuance without a prior reservation
        from django.contrib.auth import get_user_model
        equipment_id = request.data.get('equipment')
        borrower_id = request.data.get('borrower')
        borrower_username = (request.data.get('borrower_username') or '').strip()
        expected_return_raw = request.data.get('expected_return')

        if not equipment_id or (not borrower_id and not borrower_username) or not expected_return_raw:
            return Response(
                {'detail': 'Equipment, borrower, and expected return date are required for walk-in issuance.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            equipment = Equipment.objects.get(pk=equipment_id, is_active=True)
        except Equipment.DoesNotExist:
            return Response({'detail': 'Equipment not found.'}, status=status.HTTP_404_NOT_FOUND)

        if equipment.status != 'available':
            return Response({'detail': 'Equipment is not available for issuance.'}, status=status.HTTP_400_BAD_REQUEST)

        user_model = get_user_model()
        try:
            borrower = (
                user_model.objects.get(pk=borrower_id, is_active=True)
                if borrower_id
                else user_model.objects.get(username=borrower_username, is_active=True)
            )
        except user_model.DoesNotExist:
            return Response({'detail': 'Borrower account not found.'}, status=status.HTTP_404_NOT_FOUND)

        try:
            expected_return_date = datetime.strptime(str(expected_return_raw), '%Y-%m-%d').date()
        except ValueError:
            return Response({'detail': 'Invalid expected_return format. Use YYYY-MM-DD.'}, status=status.HTTP_400_BAD_REQUEST)

        if expected_return_date < timezone.localdate():
            return Response({'detail': 'Expected return date cannot be in the past.'}, status=status.HTTP_400_BAD_REQUEST)

        expected_return = timezone.make_aware(datetime.combine(expected_return_date, datetime.min.time()))
        transaction = BorrowingTransaction.objects.create(
            reservation=None,
            borrower=borrower,
            equipment=equipment,
            issuance_date=timezone.now(),
            expected_return=expected_return,
        )
        equipment.status = 'borrowed'
        equipment.save(update_fields=['status'])
        ConditionHistory.objects.create(
            equipment=equipment,
            condition=initial_condition,
            remarks='Initial walk-in issuance condition',
            recorded_by=request.user,
        )
        AuditLog.objects.create(
            user=request.user,
            action='Equipment issued (walk-in)',
            module='Issuance',
            record_id=str(transaction.pk),
            description=f'{equipment.name} to {borrower.username}',
        )
        return Response(BorrowingTransactionSerializer(transaction).data, status=status.HTTP_201_CREATED)

    @action(detail=True, methods=['post'], permission_classes=[IsCustodianOrAdministrator])
    def return_equipment(self, request, pk=None):
        transaction = self.get_object()
        if transaction.status in ('returned', 'cancelled'):
            return Response({'detail': 'Transaction is already closed.'}, status=status.HTTP_400_BAD_REQUEST)
        returned_condition = request.data.get('returned_condition', 'good')
        remarks = request.data.get('remarks', '')
        transaction.actual_return = timezone.now()
        transaction.status = 'returned'
        transaction.save(update_fields=['actual_return', 'status'])
        transaction.equipment.status = 'maintenance' if returned_condition in ('damaged', 'maintenance') else 'available'
        transaction.equipment.condition = returned_condition
        transaction.equipment.save(update_fields=['status', 'condition'])
        if transaction.reservation:
            transaction.reservation.status = 'completed'
            transaction.reservation.save(update_fields=['status'])
        ConditionHistory.objects.create(equipment=transaction.equipment, condition=returned_condition, remarks=remarks, recorded_by=request.user)
        Notification.objects.create(recipient=transaction.borrower, title='Equipment returned', message=f'{transaction.equipment.name} was marked returned.')
        AuditLog.objects.create(user=request.user, action='Equipment returned', module='Returns', record_id=str(transaction.pk), description=remarks)
        return Response(BorrowingTransactionSerializer(transaction).data)


class NotificationViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Notification.objects.all()
    serializer_class = NotificationSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return self.queryset.filter(recipient=self.request.user).order_by('-created_at')

    @action(detail=True, methods=['post'])
    def read(self, request, pk=None):
        notification = self.get_object()
        notification.is_read = True
        notification.save(update_fields=['is_read'])
        return Response(NotificationSerializer(notification).data)


@extend_schema(responses=ReportSerializer)
class ReportView(APIView):
    serializer_class = ReportSerializer
    permission_classes = [IsCustodianOrAdministrator]

    def get(self, request):
        today = timezone.localdate()
        BorrowingTransaction.objects.filter(status='issued', expected_return__date__lt=today).update(status='overdue')
        inventory = Equipment.objects.aggregate(total=Count('id'), available=Count('id', filter=Q(status='available')), borrowed=Count('id', filter=Q(status='borrowed')), maintenance=Count('id', filter=Q(status='maintenance')))
        utilization = BorrowingTransaction.objects.filter(status__in=['issued', 'returned', 'overdue']).count()
        overdue = BorrowingTransaction.objects.filter(status='overdue').count()
        category = list(Equipment.objects.values('category').annotate(total=Count('id')).order_by('-total'))
        return Response({'inventory': inventory, 'utilization_transactions': utilization, 'overdue': overdue, 'category_distribution': category})


class ForgotPasswordSendView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        import logging
        import random
        from django.contrib.auth import get_user_model
        from django.core.mail import send_mail
        from django.conf import settings
        from .models import PasswordResetCode

        email = (request.data.get('email') or '').strip()
        if not email:
            return Response({'detail': 'Email address is required.'}, status=status.HTTP_400_BAD_REQUEST)
        user = get_user_model().objects.filter(email__iexact=email, is_active=True).first()
        if not user:
            return Response({'detail': 'No active account found with that email.'}, status=status.HTTP_404_NOT_FOUND)

        code = f'{random.randint(0, 999999):06d}'
        try:
            sent = send_mail(
                'UniEquip Password Reset Code',
                f'Your UniEquip password reset code is: {code}',
                settings.DEFAULT_FROM_EMAIL,
                [user.email],
                fail_silently=False,
            )
        except Exception:
            logging.getLogger(__name__).exception('Password reset email delivery failed')
            sent = 0
        if not sent:
            return Response(
                {'detail': 'Could not send the reset code. Email delivery is not configured or is temporarily unavailable.'},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        PasswordResetCode.objects.filter(user=user, is_active=True).update(is_active=False)
        PasswordResetCode.objects.create(user=user, code=code)
        return Response({'detail': 'Verification code sent to your email.'}, status=status.HTTP_200_OK)


class ForgotPasswordVerifyView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        from django.contrib.auth import get_user_model
        from .models import PasswordResetCode

        email = (request.data.get('email') or '').strip()
        code = (request.data.get('code') or '').strip()
        user = get_user_model().objects.filter(email__iexact=email, is_active=True).first()
        if not user:
            return Response({'detail': 'Invalid email or code.', 'locked': False}, status=status.HTTP_400_BAD_REQUEST)

        reset_obj = PasswordResetCode.objects.filter(user=user, is_active=True).order_by('-created_at').first()
        if not reset_obj:
            return Response(
                {'detail': 'No active code. Please send a new code to your email.', 'locked': True},
                status=status.HTTP_400_BAD_REQUEST,
            )

        if reset_obj.code != code:
            reset_obj.attempts += 1
            if reset_obj.attempts >= 3:
                reset_obj.is_active = False
                reset_obj.save(update_fields=['attempts', 'is_active'])
                return Response(
                    {'detail': '3 wrong attempts. This code is now disabled. Please send a new code to your email.', 'locked': True},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            reset_obj.save(update_fields=['attempts'])
            remaining = 3 - reset_obj.attempts
            return Response(
                {'detail': f'Code does not match. {remaining} attempt(s) remaining.', 'locked': False},
                status=status.HTTP_400_BAD_REQUEST,
            )

        return Response({'detail': 'Code verified.'}, status=status.HTTP_200_OK)


class ForgotPasswordResetView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        from django.contrib.auth import get_user_model
        from django.contrib.auth.password_validation import validate_password
        from django.core.exceptions import ValidationError as DjangoValidationError
        from .models import PasswordResetCode

        email = (request.data.get('email') or '').strip()
        code = (request.data.get('code') or '').strip()
        new_password = request.data.get('new_password') or ''
        confirm_password = request.data.get('confirm_password') or ''

        if new_password != confirm_password:
            return Response({'detail': 'Passwords do not match.'}, status=status.HTTP_400_BAD_REQUEST)

        user = get_user_model().objects.filter(email__iexact=email, is_active=True).first()
        if not user:
            return Response({'detail': 'Account not found.'}, status=status.HTTP_400_BAD_REQUEST)

        reset_obj = PasswordResetCode.objects.filter(user=user, is_active=True, code=code).order_by('-created_at').first()
        if not reset_obj:
            return Response({'detail': 'Invalid or expired reset code.'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            validate_password(new_password, user)
        except DjangoValidationError as error:
            return Response({'detail': ' '.join(error.messages)}, status=status.HTTP_400_BAD_REQUEST)

        user.set_password(new_password)
        user.save(update_fields=['password'])
        reset_obj.is_active = False
        reset_obj.save(update_fields=['is_active'])
        return Response({'detail': f'Password changed successfully for {user.username}.'}, status=status.HTTP_200_OK)
