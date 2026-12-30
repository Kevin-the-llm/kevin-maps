"""The answers that stop a call early."""


class ApiError(Exception):
    """Ends the call with this status. The message is shown to the person."""

    def __init__(self, status, message, code=None, headers=None):
        super().__init__(message)
        self.status = status
        self.message = message
        self.code = code
        self.headers = headers or {}


def bad_request(message):
    """The request is not valid."""
    return ApiError(400, message)


def not_found():
    """There is no such call."""
    return ApiError(404, "not found")


def sign_in_again():
    """The login is missing, expired or not one of the owners'."""
    return ApiError(401, "sign in again")


def login_check_down():
    """LibreChat could not be asked. The app must not sign the person out."""
    return ApiError(
        503, "Can't check your login right now. Try again in a minute.",
        code="login_check_down", headers={"Retry-After": "30"})


def no_map_yet():
    """The first map build has not finished."""
    return ApiError(503, "The map isn't ready yet. Its first build is still running.", code="no_map_yet")


def no_route():
    """No road connects the stops."""
    return ApiError(404, "No way there on this map.", code="no_route")


def routes_down():
    """Valhalla is not set up, or does not answer."""
    return ApiError(503, "Can't work out directions right now. Try again in a minute.", code="routes_down")
