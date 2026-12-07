from django.contrib import admin

from .models import (AuditLog, BorrowingTransaction, ConditionHistory, Department,
                     Equipment, Location, Notification, Reservation, UserProfile)


@admin.register(Department)
class DepartmentAdmin(admin.ModelAdmin):
    list_display = ('name',)


@admin.register(Location)
class LocationAdmin(admin.ModelAdmin):
    list_display = ('name', 'department')


@admin.register(Equipment)
class EquipmentAdmin(admin.ModelAdmin):
    list_display = ('asset_code', 'name', 'category', 'location', 'condition', 'status', 'is_active')
    list_filter = ('category', 'condition', 'status', 'is_active')
    search_fields = ('asset_code', 'name', 'serial_number')


@admin.register(Reservation)
class ReservationAdmin(admin.ModelAdmin):
    list_display = ('id', 'borrower', 'equipment', 'start_date', 'expected_return', 'status')
    list_filter = ('status',)


@admin.register(BorrowingTransaction)
class BorrowingTransactionAdmin(admin.ModelAdmin):
    list_display = ('id', 'borrower', 'equipment', 'issuance_date', 'expected_return', 'actual_return', 'status')
    list_filter = ('status',)


admin.site.register([UserProfile, ConditionHistory, Notification, AuditLog])
