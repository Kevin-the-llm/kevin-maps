"""What the map asks Kevin: which of its own jobs a sentence means.

Kevin fills in a form, and the app does the rest with its normal search and
directions. So he never sees a position or a place name from the map, and can't
invent a place, a distance or a time.
"""

import string
import time
import unicodedata
from pathlib import Path

from kevinmaps.kevin import KevinBusy
from kevinmaps.kevin.line import KevinLine
from kevinmaps.logjson import log
from kevinmaps.routes import COSTINGS

PROMPT = string.Template((Path(__file__).parent / "ask.txt").read_text(encoding="utf-8").strip())
LABELS = ("DO", "WHAT", "TO", "MODE")
JOBS = ("find", "along", "go", "leave", "open")
LONGEST_WORDS = 200

# Shorter than the minute after which a proxy gives up on an answer.
TIMEOUT_SECONDS = 55
# Asking again for less time than this can't work out.
SHORTEST_ASK_SECONDS = 5
TRIES = 2


def one_line(text):
    """Returns a text on one line, without hidden marks. It can't close the
    prompt's <sentence>."""
    characters = []
    for character in text:
        is_hidden = unicodedata.category(character) in ("Cc", "Cf", "Zl", "Zp")
        characters.append(" " if is_hidden else character)
    line = " ".join("".join(characters).split())
    return line.replace("<", "‹").replace(">", "›")


def read_labels(answer):
    """Returns the words behind each label. "none" is the same as no words."""
    parts = {}
    for line in answer.splitlines():
        label, colon, value = line.replace("**", "").partition(":")
        label = label.strip().upper()
        if not colon or label not in LABELS or label in parts:
            continue
        value = one_line(value).strip("\"“”").rstrip(".")
        parts[label] = "" if value.lower() == "none" else value[:LONGEST_WORDS]
    return parts


def read_wish(answer):
    """Returns the form that Kevin filled in, or None when it has another shape.

    "do" is empty when the sentence is about something else."""
    parts = read_labels(answer)
    if "DO" not in parts:
        return None
    job = parts["DO"].lower()
    what = parts.get("WHAT", "")
    destination = parts.get("TO", "")
    mode = parts.get("MODE", "").lower()
    if job and job not in JOBS:
        return None
    if job in ("find", "along", "open") and not what:
        return None
    if job == "go" and not destination:
        return None
    if mode not in COSTINGS:
        mode = ""
    return {"do": job, "what": what, "to": destination, "mode": mode}


class MapsKevin:
    """Asks Kevin, and checks what he says. Nothing of it is kept or logged."""

    def __init__(self, asker):
        self._asker = asker
        self._line = KevinLine()

    def read_sentence(self, sentence):
        """Returns what the person wants, as a form. Raises KevinBusy."""
        prompt = PROMPT.substitute(sentence=one_line(sentence))
        try:
            return self._line.run(lambda seconds: self._ask_twice(prompt, seconds), TIMEOUT_SECONDS)
        except KevinBusy as error:
            log("kevin_busy", reason=str(error))
            raise

    def _ask_twice(self, prompt, seconds):
        """Asks once more when the first answer has another form than asked."""
        give_up_at = time.monotonic() + seconds
        for _try in range(TRIES):
            seconds_left = give_up_at - time.monotonic()
            if seconds_left < SHORTEST_ASK_SECONDS:
                raise KevinBusy("the answer took too long")
            wish = read_wish(self._asker.ask(prompt, seconds_left))
            if wish is not None:
                return wish
        raise KevinBusy("the answer had another form")
