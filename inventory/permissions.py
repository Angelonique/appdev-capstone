from rest_framework.permissions import BasePermission, SAFE_METHODS


def role_name(user):
    profile = getattr(user, 'profile', None)
    if profile:
        return profile.role
    if user.is_superuser:
        return 'administrator'
    return 'borrower'


class IsAdministratorOrReadOnly(BasePermission):
    def has_permission(self, request, view):
        if request.method in SAFE_METHODS:
            return request.user.is_authenticated
        return request.user.is_authenticated and role_name(request.user) in ('administrator', 'custodian')


class IsCustodianOrAdministrator(BasePermission):
    def has_permission(self, request, view):
        return request.user.is_authenticated and role_name(request.user) in ('administrator', 'custodian')
