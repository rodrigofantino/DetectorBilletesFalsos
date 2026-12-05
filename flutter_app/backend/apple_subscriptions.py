"""Server-side App Store subscription verification and status refresh."""

import os
import re
from datetime import datetime, timezone
from pathlib import Path
from uuid import NAMESPACE_URL, uuid5


APPLE_BUNDLE_ID = 'com.appsimple.fakebanknotedetector'
APPLE_PRODUCTS = {
    'fakebanknotedetector_ai_month': 'month',
    'fakebanknotedetector_ai_year': 'year',
}
APPLE_ROOTS = Path(__file__).with_name('apple_root_certificates')


def app_account_token(user):
    return str(uuid5(NAMESPACE_URL, f'{APPLE_BUNDLE_ID}:{user}'))


def enabled():
    key_path = os.getenv('APPLE_PRIVATE_KEY_PATH', '')
    configured = os.getenv('APPLE_SUBSCRIPTIONS_ENABLED') == 'true' and all(
        os.getenv(name)
        for name in (
            'APPLE_ISSUER_ID',
            'APPLE_KEY_ID',
            'APPLE_PRIVATE_KEY_PATH',
        )
    )
    try:
        key_ready = bool(key_path) and Path(key_path).is_file() and os.access(key_path, os.R_OK)
    except (OSError, ValueError):
        key_ready = False
    production_ready = _production_app_id() is not None
    sandbox_enabled = os.getenv('APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX') == 'true'
    roots_ready = all(
        (APPLE_ROOTS / name).is_file()
        for name in (
            'AppleIncRootCertificate.cer',
            'AppleRootCA-G2.cer',
            'AppleRootCA-G3.cer',
        )
    )
    return configured and key_ready and roots_ready and (production_ready or sandbox_enabled)


def _production_app_id():
    value = os.getenv('APPLE_APP_ID')
    if value is None or not value.isascii() or not value.isdigit():
        return None
    app_id = int(value)
    return app_id if app_id > 0 else None


def _environments():
    result = []
    if _production_app_id() is not None:
        result.append('Production')
    if os.getenv('APPLE_SUBSCRIPTIONS_ALLOW_SANDBOX') == 'true':
        result.append('Sandbox')
    return result


def _signed_data_verifier(environment):
    from appstoreserverlibrary.models.Environment import Environment
    from appstoreserverlibrary.signed_data_verifier import SignedDataVerifier

    app_id = _production_app_id() if environment == 'Production' else None
    if environment == 'Production' and app_id is None:
        raise ValueError('apple_configuration_invalid')
    apple_environment = (
        Environment.PRODUCTION if environment == 'Production' else Environment.SANDBOX
    )
    root_certificates = [
        (APPLE_ROOTS / name).read_bytes()
        for name in (
            'AppleIncRootCertificate.cer',
            'AppleRootCA-G2.cer',
            'AppleRootCA-G3.cer',
        )
    ]
    return SignedDataVerifier(
        root_certificates,
        True,
        apple_environment,
        APPLE_BUNDLE_ID,
        app_id,
    )


def _apple_api_client(environment):
    from appstoreserverlibrary.api_client import AppStoreServerAPIClient
    from appstoreserverlibrary.models.Environment import Environment

    environments = {
        'Production': Environment.PRODUCTION,
        'Sandbox': Environment.SANDBOX,
    }
    client_environment = environments.get(environment)
    if client_environment is None:
        raise ValueError('invalid_purchase')
    private_key = Path(os.environ['APPLE_PRIVATE_KEY_PATH']).read_bytes()
    return AppStoreServerAPIClient(
        private_key,
        os.environ['APPLE_KEY_ID'],
        os.environ['APPLE_ISSUER_ID'],
        APPLE_BUNDLE_ID,
        client_environment,
    )


def _validate_server_transaction(payload, environment, transaction_id=None):
    if (
        payload.bundleId != APPLE_BUNDLE_ID
        or payload.rawEnvironment != environment
        or payload.productId not in APPLE_PRODUCTS
        or not isinstance(payload.originalTransactionId, str)
        or not re.fullmatch(r'[0-9]{1,32}', payload.originalTransactionId)
        or (transaction_id is not None and payload.transactionId != transaction_id)
    ):
        raise ValueError('invalid_purchase')
    return payload


def _timestamp(value):
    if not isinstance(value, int) or value <= 0:
        return None
    return datetime.fromtimestamp(value / 1000, timezone.utc)


def _status_from_response(response, original_transaction_id, environment, verifier):
    if response.bundleId != APPLE_BUNDLE_ID or response.rawEnvironment != environment:
        raise ValueError('invalid_purchase')
    app_id = os.getenv('APPLE_APP_ID')
    if environment == 'Production' and app_id:
        try:
            expected_app_id = int(app_id)
        except ValueError as error:
            raise ValueError('apple_configuration_invalid') from error
        if response.appAppleId != expected_app_id:
            raise ValueError('invalid_purchase')

    now = datetime.now(timezone.utc)
    eligible = []
    for group in response.data or []:
        for item in group.lastTransactions or []:
            if item.originalTransactionId != original_transaction_id:
                continue
            if not item.signedTransactionInfo:
                continue
            transaction = _validate_server_transaction(
                verifier.verify_and_decode_transaction(item.signedTransactionInfo),
                environment,
            )
            if transaction.originalTransactionId != original_transaction_id:
                continue
            expiry = _timestamp(transaction.expiresDate)
            status = item.rawStatus
            if status == 4 and item.signedRenewalInfo:
                renewal = verifier.verify_and_decode_renewal_info(item.signedRenewalInfo)
                if renewal.rawEnvironment != environment:
                    raise ValueError('invalid_purchase')
                grace_expiry = _timestamp(renewal.gracePeriodExpiresDate)
                if grace_expiry and (expiry is None or grace_expiry > expiry):
                    expiry = grace_expiry
            active = (
                status in (1, 4)
                and expiry is not None
                and expiry > now
                and transaction.revocationDate is None
                and transaction.isUpgraded is not True
            )
            eligible.append({
                'original_transaction_id': original_transaction_id,
                'transaction_id': transaction.transactionId,
                'plan': APPLE_PRODUCTS[transaction.productId],
                'expiry': expiry.isoformat() if expiry else datetime.fromtimestamp(0, timezone.utc).isoformat(),
                'checked_at': now.isoformat(),
                'active': int(active),
                'environment': environment,
            })
    if not eligible:
        return None
    return max(eligible, key=lambda item: (item['active'], item['expiry']))


def verify_purchase(
    signed_transaction,
    expected_app_account_token,
    *,
    allow_restore_transfer=False,
):
    """Verify the StoreKit JWS, then confirm its current state with Apple."""
    from appstoreserverlibrary.api_client import APIException
    from appstoreserverlibrary.signed_data_verifier import VerificationException

    for environment in _environments():
        try:
            verifier = _signed_data_verifier(environment)
            transaction = _validate_server_transaction(
                verifier.verify_and_decode_transaction(signed_transaction), environment
            )
            transaction_id = transaction.transactionId
            if not isinstance(transaction_id, str) or not re.fullmatch(r'[0-9]{1,32}', transaction_id):
                raise ValueError('invalid_signed_transaction')
            actual_token = (
                str(transaction.appAccountToken)
                if transaction.appAccountToken is not None
                else None
            )
            token_matches = actual_token == expected_app_account_token
            if not token_matches and not allow_restore_transfer:
                raise ValueError('purchase_account_mismatch')

            client = _apple_api_client(environment)
            transaction_response = client.get_transaction_info(transaction_id)
            transaction = _validate_server_transaction(
                verifier.verify_and_decode_transaction(transaction_response.signedTransactionInfo),
                environment,
                transaction_id,
            )
            server_token = (
                str(transaction.appAccountToken)
                if transaction.appAccountToken is not None
                else None
            )
            if server_token != actual_token:
                raise ValueError('invalid_purchase')
            status_response = client.get_all_subscription_statuses(
                transaction.originalTransactionId
            )
            status = _status_from_response(
                status_response,
                transaction.originalTransactionId,
                environment,
                verifier,
            )
            if status is not None:
                if not token_matches and status['active'] != 1:
                    raise ValueError('invalid_purchase')
                status['app_account_token_matches'] = token_matches
                return status
            if not token_matches:
                raise ValueError('invalid_purchase')
            now = datetime.now(timezone.utc)
            expiry = _timestamp(transaction.expiresDate)
            return {
                'original_transaction_id': transaction.originalTransactionId,
                'transaction_id': transaction_id,
                'plan': APPLE_PRODUCTS[transaction.productId],
                'expiry': expiry.isoformat() if expiry else datetime.fromtimestamp(0, timezone.utc).isoformat(),
                'checked_at': now.isoformat(),
                'active': 0,
                'environment': environment,
                'app_account_token_matches': token_matches,
            }
        except VerificationException:
            continue
        except APIException as error:
            if error.http_status_code == 404:
                continue
            raise
    raise ValueError('invalid_purchase')


def refresh_status(original_transaction_id, environment):
    client = _apple_api_client(environment)
    verifier = _signed_data_verifier(environment)
    response = client.get_all_subscription_statuses(original_transaction_id)
    return _status_from_response(response, original_transaction_id, environment, verifier)
