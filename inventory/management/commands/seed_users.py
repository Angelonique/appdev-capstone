import os

from django.contrib.auth.models import User
from django.core.management.base import BaseCommand

from inventory.models import UserProfile


class Command(BaseCommand):
    help = 'Create default administrator and staff/custodian accounts.'

    def handle(self, *args, **options):
        accounts = (
            {
                'username': os.getenv('ADMIN_USERNAME', 'admin'),
                'email': os.getenv('ADMIN_EMAIL', 'admin@university.edu'),
                'password': os.getenv('ADMIN_PASSWORD', 'Admin123!'),
                'role': 'administrator',
                'is_staff': True,
                'is_superuser': True,
            },
            {
                'username': os.getenv('STAFF_USERNAME', 'staff'),
                'email': os.getenv('STAFF_EMAIL', 'staff@university.edu'),
                'password': os.getenv('STAFF_PASSWORD', 'Staff123!'),
                'role': 'custodian',
                'is_staff': True,
                'is_superuser': False,
            },
        )

        for account in accounts:
            user, created = User.objects.update_or_create(
                username=account['username'],
                defaults={
                    'email': account['email'],
                    'is_staff': account['is_staff'],
                    'is_superuser': account['is_superuser'],
                },
            )
            if created:
                user.set_password(account['password'])
                user.save()
            else:
                user.set_password(account['password'])
                user.save()
            UserProfile.objects.update_or_create(user=user, defaults={'role': account['role']})
            status = 'Created' if created else 'Updated'
            self.stdout.write(self.style.SUCCESS(f"{status} {account['role']} account: {account['username']}"))
