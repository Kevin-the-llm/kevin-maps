"""What the map asks Kevin: which of its own jobs a sentence means, and what
the web says about a business's hours.

Kevin fills in a form, and the app does the rest with its normal search and
directions. So he never sees a position, and can't invent a place, a distance
or a time.
"""

import string
import time
from pathlib import Path

from kevinmaps.kevin import KevinBusy
from kevinmaps.kevin.hours import make_prompt, read_form
from kevinmaps.kevin.labels import one_line, read_labels
from kevinmaps.kevin.line import KevinLine
from kevinmaps.logjson import log
from kevinmaps.routes import COSTINGS

PROMPT = string.Template((Path(__file__).parent / "ask.txt").read_text(encoding="utf-8").strip())
LABELS = ("DO", "WHAT", "TO", "MODE")
JOBS = ("find", "along", "go", "leave", "open")

# Shorter than the minute after which a proxy gives up on an answer.
TIMEOUT_SECONDS = 55
# The web search before it takes some of that minute.
HOURS_TIMEOUT_SECONDS = 35
# Asking again for less time than this can't work out.
SHORTEST_ASK_SECONDS = 5
TRIES = 2


def read_wish(answer):
    """Returns the form that Kevin filled in, or None when it has another shape.

    "do" is empty when the sentence is about something else."""
    parts = read_labels(answer, LABELS)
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
        return self._ask(prompt, read_wish, TIMEOUT_SECONDS)

    def read_hours(self, name, town, results):
        """Returns a business's hours out of search results. Raises KevinBusy."""
        prompt = make_prompt(name, town, results)
        return self._ask(prompt, lambda answer: read_form(answer, results), HOURS_TIMEOUT_SECONDS)

    def _ask(self, prompt, read, timeout_seconds):
        """Waits in the line, and returns what read makes of Kevin's answer."""
        try:
            return self._line.run(lambda seconds: self._ask_twice(prompt, read, seconds), timeout_seconds)
        except KevinBusy as error:
            log("kevin_busy", reason=str(error))
            raise

    def _ask_twice(self, prompt, read, seconds):
        """Asks once more when the first answer has another form than asked."""
        give_up_at = time.monotonic() + seconds
        for _try in range(TRIES):
            seconds_left = give_up_at - time.monotonic()
            if seconds_left < SHORTEST_ASK_SECONDS:
                raise KevinBusy("the answer took too long")
            form = read(self._asker.ask(prompt, seconds_left))
            if form is not None:
                return form
        raise KevinBusy("the answer had another form")
