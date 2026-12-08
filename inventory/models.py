from django.conf import settings
from django.db import models


class Department(models.Model):
    name = models.CharField(max_length=120)

    def __str__(self):
        return self.name


class Location(models.Model):
    name = models.CharField(max_length=120)
    department = models.ForeignKey(Department, on_delete=models.PROTECT, null=True, blank=True)

    def __str__(self):
        return self.name


class UserProfile(models.Model):
    ROLE_CHOICES = [('administrator', 'Administrator'), ('custodian', 'Custodian'), ('borrower', 'Borrower')]

    user = models.OneToOneField(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='profile')
    role = models.CharField(max_length=20, choices=ROLE_CHOICES, default='borrower')
    department = models.ForeignKey(Department, on_delete=models.SET_NULL, null=True, blank=True)

    def __str__(self):
        return f'{self.user.get_full_name() or self.user.username} - {self.get_role_display()}'


class Equipment(models.Model):
    CONDITION_CHOICES = [('excellent', 'Excellent'), ('good', 'Good'), ('fair', 'Fair'), ('damaged', 'Damaged'), ('maintenance', 'Under Maintenance')]
    STATUS_CHOICES = [('available', 'Available'), ('reserved', 'Reserved'), ('borrowed', 'Borrowed'), ('maintenance', 'Under Maintenance'), ('inactive', 'Inactive')]

    asset_code = models.CharField(max_length=30, unique=True)
    name = models.CharField(max_length=180)
    category = models.CharField(max_length=80)
    serial_number = models.CharField(max_length=120, blank=True)
    item_type = models.CharField(max_length=80, blank=True)
    is_active = models.BooleanField(default=True)
    qr_code = models.ImageField(upload_to='equipment_qr/', blank=True, null=True)
    location = models.ForeignKey(Location, on_delete=models.PROTECT, null=True, blank=True)
    department = models.ForeignKey(Department, on_delete=models.PROTECT, null=True, blank=True)
    custodian = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True)
    condition = models.CharField(max_length=20, choices=CONDITION_CHOICES, default='good')
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='available')
    manufacturer = models.CharField(max_length=120, blank=True)
    model = models.CharField(max_length=120, blank=True)
    description = models.TextField(blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    def qr_payload(self):
        serial_number = self.serial_number or 'Not recorded'
        model = self.model or 'Not recorded'
        return f'Asset Code: {self.asset_code}\nName: {self.name}\nSerial Number: {serial_number}\nModel: {model}'

    def __str__(self):
        return f'{self.asset_code} - {self.name}'


class Reservation(models.Model):
    STATUS_CHOICES = [('pending', 'Pending'), ('approved', 'Approved'), ('rejected', 'Rejected'), ('cancelled', 'Cancelled'), ('completed', 'Completed')]

    borrower = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    equipment = models.ForeignKey(Equipment, on_delete=models.PROTECT)
    requested_at = models.DateTimeField(auto_now_add=True)
    start_date = models.DateField()
    expected_return = models.DateField()
    purpose = models.TextField()
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='pending')
    review_notes = models.TextField(blank=True)


class BorrowingTransaction(models.Model):
    STATUS_CHOICES = [('approved', 'Approved'), ('issued', 'Issued'), ('returned', 'Returned'), ('overdue', 'Overdue'), ('cancelled', 'Cancelled')]

    reservation = models.ForeignKey(Reservation, on_delete=models.PROTECT, null=True, blank=True)
    borrower = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    equipment = models.ForeignKey(Equipment, on_delete=models.PROTECT)
    issuance_date = models.DateTimeField()
    expected_return = models.DateTimeField()
    actual_return = models.DateTimeField(null=True, blank=True)
    status = models.CharField(max_length=20, choices=STATUS_CHOICES, default='issued')


class ConditionHistory(models.Model):
    equipment = models.ForeignKey(Equipment, on_delete=models.CASCADE, related_name='condition_history')
    condition = models.CharField(max_length=20, choices=Equipment.CONDITION_CHOICES)
    remarks = models.TextField(blank=True)
    recorded_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True)
    recorded_at = models.DateTimeField(auto_now_add=True)


class Notification(models.Model):
    recipient = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='inventory_notifications')
    title = models.CharField(max_length=150)
    message = models.TextField()
    is_read = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)


class AuditLog(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True)
    action = models.CharField(max_length=100)
    module = models.CharField(max_length=100)
    record_id = models.CharField(max_length=50, blank=True)
    description = models.TextField(blank=True)
    timestamp = models.DateTimeField(auto_now_add=True)


class PasswordResetCode(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='reset_codes')
    code = models.CharField(max_length=6)
    attempts = models.PositiveSmallIntegerField(default=0)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f'{self.user.username} ({self.code})'
