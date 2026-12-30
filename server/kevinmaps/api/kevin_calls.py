"""The calls that ask Kevin: what a sentence means, and what somebody said."""

import base64
import binascii

from kevinmaps.api.errors import ApiError, bad_request
from kevinmaps.api.values import read_text
from kevinmaps.kevin import KevinBusy

MAX_SENTENCE_LENGTH = 500
# About 20 seconds as the phone records it: 16,000 samples of 2 bytes a second.
MAX_SOUND_BYTES = 640 * 1024
# As text, sound is a third longer.
MAX_HEAR_REQUEST_BYTES = 900 * 1024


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


def cannot_hear():
    """The home has no speech program, or it can't answer now."""
    return ApiError(503, "Kevin can't hear right now. You can type it.", code="kevin_busy")


def read_sound(body):
    """Returns the recording, which JSON holds as base64 text."""
    text = body.get("sound")
    if not isinstance(text, str):
        raise bad_request("sound must be a .wav file as base64 text")
    try:
        sound = base64.b64decode(text, validate=True)
    except (binascii.Error, ValueError):
        raise bad_request("sound must be a .wav file as base64 text") from None
    if not sound.startswith(b"RIFF") or len(sound) > MAX_SOUND_BYTES:
        raise bad_request("sound must be a .wav file of at most 20 seconds")
    return sound


def post_hear(request):
    """POST /v1/kevin/hear"""
    sound = read_sound(request.read_json(MAX_HEAR_REQUEST_BYTES))
    ears = request.server.services.ears
    if ears is None:
        raise cannot_hear()
    try:
        return 200, {"text": ears.hear(sound, request.token)}
    except KevinBusy:
        raise cannot_hear() from None
