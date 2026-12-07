from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers

from .models import AuditLog, BorrowingTransaction, ConditionHistory, Equipment, Notification, Reservation, UserProfile


class UserProfileSerializer(serializers.ModelSerializer):
    class Meta:
        model = UserProfile
        fields = ['role', 'department']


class UserSerializer(serializers.ModelSerializer):
    profile = UserProfileSerializer(read_only=True)

    class Meta:
        model = get_user_model()
        fields = ['id', 'username', 'first_name', 'last_name', 'email', 'profile']


class LoginSerializer(serializers.Serializer):
    username = serializers.CharField()
    password = serializers.CharField(write_only=True)


class RegisterSerializer(serializers.Serializer):
    first_name = serializers.CharField(max_length=150)
    last_name = serializers.CharField(max_length=150)
    username = serializers.CharField(max_length=150)
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True)
    confirm_password = serializers.CharField(write_only=True)

    def validate_username(self, value):
        username = value.strip()
        if get_user_model().objects.filter(username=username).exists():
            raise serializers.ValidationError('This username is already registered.')
        return username

    def validate_email(self, value):
        email = value.strip()
        if get_user_model().objects.filter(email=email).exists():
            raise serializers.ValidationError('This email is already registered.')
        return email

    def validate(self, attrs):
        if attrs['password'] != attrs['confirm_password']:
            raise serializers.ValidationError({'confirm_password': 'Passwords do not match.'})
        try:
            validate_password(attrs['password'])
        except DjangoValidationError as error:
            raise serializers.ValidationError({'password': list(error.messages)})
        return attrs

    def create(self, validated_data):
        user_model = get_user_model()
        user = user_model.objects.create_user(
            username=validated_data['username'],
            email=validated_data['email'],
            password=validated_data['password'],
            first_name=validated_data['first_name'].strip(),
            last_name=validated_data['last_name'].strip(),
        )
        UserProfile.objects.update_or_create(user=user, defaults={'role': 'borrower'})
        return user


class ReportSerializer(serializers.Serializer):
    inventory = serializers.DictField()
    utilization_transactions = serializers.IntegerField()
    overdue = serializers.IntegerField()
    category_distribution = serializers.ListField(child=serializers.DictField())


class EquipmentSerializer(serializers.ModelSerializer):
    availability = serializers.SerializerMethodField(help_text='Whether the equipment is active and currently available.')
    location_name = serializers.CharField(source='location.name', read_only=True, default='')

    class Meta:
        model = Equipment
        fields = ['id', 'asset_code', 'name', 'category', 'item_type', 'serial_number', 'location', 'location_name', 'department', 'custodian', 'condition', 'status', 'is_active', 'manufacturer', 'model', 'description', 'qr_code', 'availability', 'created_at']
        read_only_fields = ['id', 'created_at', 'qr_code']

    def get_availability(self, obj) -> bool:
        return obj.is_active and obj.status == 'available'


class ReservationSerializer(serializers.ModelSerializer):
    borrower_detail = UserSerializer(source='borrower', read_only=True)
    equipment_detail = EquipmentSerializer(source='equipment', read_only=True)

    class Meta:
        model = Reservation
        fields = ['id', 'borrower', 'borrower_detail', 'equipment', 'equipment_detail', 'requested_at', 'start_date', 'expected_return', 'purpose', 'status', 'review_notes']
        read_only_fields = ['id', 'requested_at', 'borrower', 'status', 'review_notes']

    def validate(self, attrs):
        equipment = attrs['equipment']
        start_date = attrs['start_date']
        expected_return = attrs['expected_return']
        if start_date > expected_return:
            raise serializers.ValidationError({'expected_return': 'Expected return must not precede the start date.'})
        if not equipment.is_active or equipment.status != 'available':
            raise serializers.ValidationError({'equipment': 'This equipment is not available.'})
        conflict = Reservation.objects.filter(equipment=equipment, status__in=['pending', 'approved'], start_date__lt=expected_return, expected_return__gt=start_date).exists()
        if conflict:
            raise serializers.ValidationError({'equipment': 'This equipment has a conflicting reservation.'})
        return attrs

    def create(self, validated_data):
        validated_data['borrower'] = self.context['request'].user
        return super().create(validated_data)


class BorrowingTransactionSerializer(serializers.ModelSerializer):
    borrower_detail = UserSerializer(source='borrower', read_only=True)
    equipment_detail = EquipmentSerializer(source='equipment', read_only=True)

    class Meta:
        model = BorrowingTransaction
        fields = ['id', 'reservation', 'borrower', 'borrower_detail', 'equipment', 'equipment_detail', 'issuance_date', 'expected_return', 'actual_return', 'status']
        read_only_fields = ['id', 'borrower', 'actual_return', 'status']


class ConditionHistorySerializer(serializers.ModelSerializer):
    class Meta:
        model = ConditionHistory
        fields = ['id', 'equipment', 'condition', 'remarks', 'recorded_by', 'recorded_at']
        read_only_fields = ['id', 'recorded_by', 'recorded_at']


class NotificationSerializer(serializers.ModelSerializer):
    class Meta:
        model = Notification
        fields = ['id', 'title', 'message', 'is_read', 'created_at']
