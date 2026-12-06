import base64
import hashlib
import hmac
import json
import os
import re
import time
import urllib.error
import urllib.request
from pathlib import Path
from uuid import uuid4


PACKAGE = 'com.appsimple.DetectorBilleteFalso2'


class GuestProofError(Exception):
    pass


def session_key(platform, identity):
    secret = os.getenv('GUEST_SESSION_SECRET', '')
    if len(secret) < 32:
        raise GuestProofError('guest_unavailable')
    return base64.urlsafe_b64encode(hmac.digest(secret.encode(), f'{platform}:{identity}'.encode(), 'sha256')).decode().rstrip('=')


def android_identity(data):
    device_id, token = data.get('deviceId'), data.get('integrityToken')
    signature = os.getenv('PLAY_GUEST_CERT_SHA256', '')
    if os.getenv('PLAY_GUEST_ENABLED') != 'true' or not signature:
        raise GuestProofError('guest_unavailable')
    hex_signature = signature.replace(':', '')
    if re.fullmatch('[0-9a-fA-F]{64}', hex_signature):
        signature = base64.urlsafe_b64encode(bytes.fromhex(hex_signature)).decode()
    if not isinstance(device_id, str) or not re.fullmatch('[a-f0-9]{16}', device_id):
        raise GuestProofError('invalid_device_proof')
    if not isinstance(token, str) or not 20 < len(token) <= 32_768:
        raise GuestProofError('invalid_device_proof')

    from google.auth import default
    from google.auth.transport.requests import AuthorizedSession

    credentials, _ = default(scopes=['https://www.googleapis.com/auth/playintegrity'])
    with AuthorizedSession(credentials) as client:
        url = f'https://playintegrity.googleapis.com/v1/{PACKAGE}:decodeIntegrityToken'
        response = client.post(url, json={'integrityToken': token}, timeout=10)
        if response.status_code == 400:
            raise GuestProofError('invalid_device_proof')
        response.raise_for_status()
        verdict = response.json()['tokenPayloadExternal']
    request = verdict.get('requestDetails', {})
    app = verdict.get('appIntegrity', {})
    device = verdict.get('deviceIntegrity', {})
    account = verdict.get('accountDetails', {})
    request_hash = base64.urlsafe_b64encode(hashlib.sha256(f'banknote-guest-v1:{device_id}'.encode()).digest()).decode().rstrip('=')
    age = time.time() * 1000 - int(request.get('timestampMillis', 0))
    if (request.get('requestPackageName') != PACKAGE or request.get('requestHash') != request_hash or
            not -10_000 <= age <= 120_000 or app.get('packageName') != PACKAGE or
            app.get('appRecognitionVerdict') != 'PLAY_RECOGNIZED' or
            not any(item.rstrip('=') == signature.rstrip('=') for item in app.get('certificateSha256Digest', [])) or
            'MEETS_DEVICE_INTEGRITY' not in device.get('deviceRecognitionVerdict', []) or
            account.get('appLicensingVerdict') != 'LICENSED'):
        raise GuestProofError('invalid_device_proof')
    return device_id


def apple_device_check(data, action, bits=None):
    token = data.get('updateDeviceToken' if action == 'update_two_bits' else 'deviceToken')
    key_file = os.getenv('APPLE_DEVICECHECK_KEY_FILE')
    key_id = os.getenv('APPLE_DEVICECHECK_KEY_ID')
    team_id = os.getenv('APPLE_DEVICECHECK_TEAM_ID')
    if not key_file or not key_id or not team_id or os.getenv('APPLE_GUEST_ENABLED') != 'true':
        raise GuestProofError('guest_unavailable')
    if not isinstance(token, str) or not 20 < len(token) <= 4096:
        raise GuestProofError('invalid_device_proof')
    if action == 'update_two_bits' and token == data.get('deviceToken'):
        raise GuestProofError('invalid_device_proof')

    import jwt

    now = int(time.time())
    claim = jwt.encode({'iss': team_id, 'iat': now}, Path(key_file).read_text(),
                       algorithm='ES256', headers={'kid': key_id})
    host = ('api.development.devicecheck.apple.com' if os.getenv('APPLE_DEVICECHECK_DEVELOPMENT') == 'true'
            else 'api.devicecheck.apple.com')
    body = {'device_token': token, 'transaction_id': str(uuid4()), 'timestamp': now * 1000, **(bits or {})}
    request = urllib.request.Request(f'https://{host}/v1/{action}', data=json.dumps(body).encode(),
                                     headers={'Authorization': f'Bearer {claim}', 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=8) as response:
            payload = response.read()
    except urllib.error.HTTPError as error:
        if error.code == 400:
            raise GuestProofError('invalid_device_proof') from None
        raise
    if action == 'query_two_bits':
        # Apple sends a successful empty response when the app has never written bits.
        if not payload or payload.strip() in (b'Bit State Not Found', b'Failed to find bit state'):
            return {'bit0': False, 'bit1': False}
        result = json.loads(payload)
        if not all(type(result.get(bit)) is bool for bit in ('bit0', 'bit1')):
            raise GuestProofError('guest_unavailable')
        return {bit: result[bit] for bit in ('bit0', 'bit1')}
    return None
