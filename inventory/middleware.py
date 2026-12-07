import re

from django.shortcuts import render

MOBILE_UA_RE = re.compile(r'Android|iPhone|iPad|iPod|Mobile|webOS|BlackBerry|IEMobile|Opera Mini', re.IGNORECASE)


class MobileApkPromptMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        path = request.path or '/'
        is_mobile_ua = bool(MOBILE_UA_RE.search(request.META.get('HTTP_USER_AGENT', '')))
        is_mobile_hint = request.META.get('HTTP_SEC_CH_UA_MOBILE') == '?1'
        if (
            not path.startswith(('/api/', '/admin/', '/static/', '/media/', '/download-apk/'))
            and request.GET.get('desktop') != '1'
            and (is_mobile_ua or is_mobile_hint)
        ):
            return render(request, 'inventory/mobile_download.html')
        return self.get_response(request)
