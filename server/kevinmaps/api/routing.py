"""Finds the call for a method and path."""

import dataclasses
import re
import urllib.parse
from collections.abc import Callable


@dataclasses.dataclass(frozen=True)
class Route:
    """One call: its path template and the function that answers it."""

    method: str
    template: str
    pattern: re.Pattern
    answer: Callable
    needs_login: bool


def compile_routes(routes):
    """Turns (method, template, function, needs login) rows into Routes."""
    compiled_routes = []
    for method, template, answer, needs_login in routes:
        # "/v1/map/sprites/{name}" becomes "/v1/map/sprites/(?P<name>[^/]+)".
        pattern = re.compile(re.sub(r"\{(\w+)\}", r"(?P<\1>[^/]+)", template))
        compiled_routes.append(Route(method, template, pattern, answer, needs_login))
    return compiled_routes


def find_route(routes, method, path):
    """Returns the route and its path values. The route is None when nothing
    matches."""
    for route in routes:
        match = route.pattern.fullmatch(path)
        if match is None or route.method != method:
            continue
        path_values = {}
        for name, value in match.groupdict().items():
            path_values[name] = urllib.parse.unquote(value)
        return route, path_values
    return None, {}
