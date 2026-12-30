"""The plain data that the service's parts hand to each other."""

import dataclasses


@dataclasses.dataclass(frozen=True)
class Person:
    """Someone who may use the app. The id holds their address."""

    id: str
    name: str
