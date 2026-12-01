"""GET /api/v1/license, POST /api/v1/license/activate - the shop licence, shared by every PC in the store.

No login needed: the licence screen comes before the login screen, and a key only works for this
server's machine ID, so activating from any counter is safe.
"""
from flask import Blueprint, current_app, jsonify, request

from app.errors.exceptions import ValidationError
from app.errors.handlers import error_response
from app.services import license_service

license_bp = Blueprint("license", __name__)


@license_bp.get("/license")
def get_license():
    # required=false in development: the app then skips the licence screen.
    return jsonify({**license_service.current_status().to_dict(),
                    "required": bool(current_app.config.get("LICENSE_REQUIRED")),
                    "online": license_service.online_enabled()})


@license_bp.post("/license/activate")
def activate_license():
    key = (request.get_json(silent=True) or {}).get("key")
    if not isinstance(key, str) or not key.strip():
        raise ValidationError("Enter the licence key.")
    return _status_reply(license_service.activate(key))


def _field(data: dict, name: str, label: str) -> str:
    value = data.get(name)
    if not isinstance(value, str) or not value.strip():
        raise ValidationError(f"Enter the {label}.")
    return value.strip()


@license_bp.post("/license/otp")
def send_licence_otp():
    """Step 1 of trial / activate with mobile: the licence server sends an OTP (email or SMS)."""
    data = request.get_json(silent=True) or {}
    email = data.get("email") if isinstance(data.get("email"), str) else None
    sent = license_service.request_otp(_field(data, "mobile", "mobile number"), (email or "").strip() or None)
    return jsonify({"sent": True, "to": sent.get("to")})


@license_bp.post("/license/trial")
def start_licence_trial():
    data = request.get_json(silent=True) or {}
    return _status_reply(license_service.start_trial(
        _field(data, "mobile", "mobile number"), _field(data, "otp", "OTP"), _field(data, "shop_name", "shop name")))


@license_bp.post("/license/activate-online")
def activate_licence_online():
    data = request.get_json(silent=True) or {}
    return _status_reply(license_service.activate_online(
        _field(data, "mobile", "mobile number"), _field(data, "otp", "OTP")))


def _status_reply(status):
    if not status.valid:
        # code: LICENSE_INVALID_KEY / LICENSE_WRONG_MACHINE / LICENSE_EXPIRED
        return error_response(400, f"LICENSE_{status.reason.upper()}", "The licence key was not accepted.",
                              status.to_dict())
    return jsonify(status.to_dict())