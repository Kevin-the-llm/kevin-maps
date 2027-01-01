"""Finds routes that go around closed roads, and the fastest one in the traffic."""

import dataclasses

from kevinmaps.routes import NoRoute, RoutesDown
from kevinmaps.traffic.events import CLOSED
from kevinmaps.traffic.jams import find_jams
from kevinmaps.traffic.on_route import events_on, points_to_avoid, route_spots

# A way around a closure can lead to the next one.
MOST_QUESTIONS = 4


@dataclasses.dataclass(frozen=True)
class CheckedRoute:
    """A route as Valhalla wrote it, and the events on it."""

    route: dict
    spots: list
    events_on_route: list

    def closures(self):
        """Lists the closed roads that the route still uses."""
        return [found for found in self.events_on_route if found.event.kind == CLOSED]

    def added_seconds(self):
        """Returns how much longer the traffic of now makes the trip."""
        return sum(found.added_seconds for found in self.events_on_route)

    def seconds_now(self):
        """Returns how long the trip takes with the traffic of now."""
        return self.route["duration"] + self.added_seconds()


@dataclasses.dataclass(frozen=True)
class OpenRoutes:
    """The routes, and the closures that they go around, as they were on the way."""

    routes: list
    avoided: list


def check_route(route, events, speeds):
    """Finds the events and the slow traffic on a route."""
    if not events and not speeds:
        return CheckedRoute(route, [], [])
    spots = route_spots(route)
    found = events_on(spots, events) + find_jams(spots, speeds)
    found.sort(key=lambda on_route: on_route.spot_numbers[0])
    return CheckedRoute(route, spots, found)


def without_closures(checked):
    """Returns the routes that use no closed road."""
    return [route for route in checked if not route.closures()]


def ask_around(routes, stops, mode, avoid, unwanted_roads):
    """Asks for routes around closed roads. Returns None when there are none."""
    try:
        return routes.find(stops, mode, avoid, unwanted_roads)
    except (NoRoute, RoutesDown):
        # The way through the closure is better than no way. It says so.
        return None


def find_open_routes(routes, stops, mode, events, speeds, unwanted_roads=()):
    """Returns the best routes that no closure is known on.

    Only a road that a route really uses is avoided, and the new route is checked
    again. When every way is closed, the routes come with their closures."""
    found = routes.find(stops, mode, unwanted_roads=unwanted_roads)
    checked = [check_route(route, events, speeds) for route in found]
    open_routes = without_closures(checked)
    avoid = []
    met_closures = {}
    for _question in range(MOST_QUESTIONS - 1):
        best = checked[0]
        if not best.closures():
            break
        for closure in best.closures():
            met_closures[closure.event.id] = closure
            avoid.extend(points_to_avoid(closure, best.spots))
        found = ask_around(routes, stops, mode, avoid, unwanted_roads)
        if found is None:
            break
        checked = [check_route(route, events, speeds) for route in found]
        # A later answer can be worse, and an open route is never given up for it.
        open_routes = without_closures(checked) or open_routes
    shown = open_routes or checked
    # Valhalla's order also counts turns, tolls and bike lanes. So it stays, unless
    # there is a jam on the best route, which Valhalla can't know.
    if shown[0].added_seconds() > 0:
        shown.sort(key=CheckedRoute.seconds_now)
    still_met = {found.event.id for route in shown for found in route.closures()}
    avoided = [closure for event_id, closure in met_closures.items() if event_id not in still_met]
    return OpenRoutes(shown, avoided)
