from django.db import migrations


def clear_records(apps, schema_editor):
    BorrowingTransaction = apps.get_model('inventory', 'BorrowingTransaction')
    Reservation = apps.get_model('inventory', 'Reservation')
    AuditLog = apps.get_model('inventory', 'AuditLog')
    Equipment = apps.get_model('inventory', 'Equipment')
    Location = apps.get_model('inventory', 'Location')
    Department = apps.get_model('inventory', 'Department')

    BorrowingTransaction.objects.all().delete()
    Reservation.objects.all().delete()
    AuditLog.objects.all().delete()
    Equipment.objects.all().delete()
    Location.objects.all().delete()
    Department.objects.all().delete()


class Migration(migrations.Migration):
    dependencies = [
        ('inventory', '0001_initial'),
    ]

    operations = [
        migrations.RunPython(clear_records, migrations.RunPython.noop),
    ]
