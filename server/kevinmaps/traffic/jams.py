"""Finds the slow traffic on a route, and how much longer the trip gets."""

import dataclasses

from kevinmaps.traffic.events import SLOW, RoadEvent
from kevinmaps.traffic.on_route import EventOnRoute, nearest_spot, road_words, spots_by_cell
from kevinmaps.traffic.sensors import KMH_PER_MPH, RoadSpeed

# A sensor stands beside the road, and some highways are wide.
SENSOR_NEAR_KM = 0.06
# Below this part of the usual speed, traffic is slow.
SLOW_PART = 0.7
# A sensor says little about the road far away from it.
MOST_KM_FROM_SENSOR = 1.5
# A jam that costs less than this is not worth telling.
FEWEST_SECONDS_ADDED = 30


@dataclasses.dataclass(frozen=True)
class SensorOnRoute:
    """A sensor that the route passes, and the road that it stands for."""

    speed: RoadSpeed
    spot_number: int
    usual_kmh: float | None
    km_before: float
    km_after: float

    def is_slow(self):
        """Says whether cars are much slower than the route expects."""
        return self.usual_kmh is not None and self.speed.kmh < self.usual_kmh * SLOW_PART

    def added_seconds(self):
        """Works out how much longer the road takes at the speed of now."""
        km = self.km_before + self.km_after
        return (km / self.speed.kmh - km / self.usual_kmh) * 3600


def find_passed(spots, speeds):
    """Lists (spot number, speed) for the sensors on the route, in its order."""
    cells = spots_by_cell(spots)
    roads_of_route = set()
    for spot in spots:
        roads_of_route |= spot.roads
    passed = []
    for speed in speeds:
        road = road_words(speed.road)
        if road not in roads_of_route:
            continue
        number = nearest_spot(speed.position, speed.direction, road, spots, cells, SENSOR_NEAR_KM)
        if number is not None:
            passed.append((number, speed))
    passed.sort(key=lambda pair: pair[0])
    return passed


def sensors_on(spots, speeds):
    """Lists the sensors on the route. Each stands for the road up to half the
    way to the next one, and never for more than a little."""
    passed = find_passed(spots, speeds)
    sensors = []
    for index, (number, speed) in enumerate(passed):
        km_ahead = spots[number].km_ahead
        km_before = km_ahead
        if index > 0:
            km_before = (km_ahead - spots[passed[index - 1][0]].km_ahead) / 2
        km_after = spots[-1].km_ahead - km_ahead
        if index < len(passed) - 1:
            km_after = (spots[passed[index + 1][0]].km_ahead - km_ahead) / 2
        km_before = min(km_before, MOST_KM_FROM_SENSOR)
        km_after = min(km_after, MOST_KM_FROM_SENSOR)
        sensors.append(SensorOnRoute(speed, number, spots[number].kmh, km_before, km_after))
    return sensors


def make_jam(sensors, spots):
    """Makes one event of slow sensors that follow each other on one road."""
    slowest = min(sensors, key=lambda sensor: sensor.speed.kmh).speed
    first = sensors[0]
    mph = round(slowest.kmh / KMH_PER_MPH)
    event = RoadEvent(
        id=f"slow-{first.speed.id}", kind=SLOW, road=first.speed.road, direction=first.speed.direction,
        summary=f"Cars go about {mph} mph", positions=(first.speed.position,))
    numbers = tuple(sensor.spot_number for sensor in sensors)
    added_seconds = sum(sensor.added_seconds() for sensor in sensors)
    first_spot = spots[numbers[0]]
    last_spot = spots[numbers[-1]]
    km_long = last_spot.km_ahead - first_spot.km_ahead + sensors[-1].km_after
    return EventOnRoute(event, numbers, first_spot, added_seconds, km_long)


def find_jams(spots, speeds):
    """Lists the slow parts of a route, in the order of the trip."""
    jams = []
    slow_sensors = []
    for sensor in sensors_on(spots, speeds):
        is_new_road = slow_sensors and slow_sensors[-1].speed.road != sensor.speed.road
        if slow_sensors and (is_new_road or not sensor.is_slow()):
            jams.append(make_jam(slow_sensors, spots))
            slow_sensors = []
        if sensor.is_slow():
            slow_sensors.append(sensor)
    if slow_sensors:
        jams.append(make_jam(slow_sensors, spots))
    return [jam for jam in jams if jam.added_seconds >= FEWEST_SECONDS_ADDED]
