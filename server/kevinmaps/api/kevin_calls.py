"""The call that asks Kevin what a sentence means."""

from kevinmaps.api.errors import ApiError, bad_request
from kevinmaps.api.values import read_text
from kevinmaps.kevin import KevinBusy

MAX_SENTENCE_LENGTH = 500


def kevin_busy():
    """Kevin is not set up, or can't answer now."""
    return ApiError(
        503, "Kevin can't answer right now. The search and directions still work.", code="kevin_busy")


def post_ask(request):
    """POST /v1/kevin/ask"""
    sentence = read_text(request.read_json(), "sentence", MAX_SENTENCE_LENGTH)
    if not sentence.strip():
        raise bad_request("sentence must not be empty")
    kevin = request.server.services.kevin
    if kevin is None:
        raise kevin_busy()
    try:
        return 200, kevin.read_sentence(sentence)
    except KevinBusy:
        raise kevin_busy() from None
