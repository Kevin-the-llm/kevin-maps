package io.github.kevin_the_llm.kevinmaps.car

/** The drive in integration_test/short_route.dart with straight streets and only what the guide needs. */
const val SHORT_ROUTE = """
{
  "code": "Ok",
  "waypoints": [{"location": [-93.606301, 41.589454]}, {"location": [-93.612051, 41.58779]}],
  "routes": [{
    "distance": 567.9, "duration": 63.3, "weight": 166.3, "weight_name": "auto",
    "geometry": "{klinAxxgpqD`hAnqJ|]cJ",
    "legs": [{
      "distance": 567.9, "duration": 63.3, "weight": 166.3, "summary": "", "via_waypoints": [],
      "steps": [
        {
          "distance": 511.1, "duration": 48.2, "weight": 114.1, "mode": "driving", "driving_side": "right",
          "name": "East Walnut Street", "geometry": "{klinAxxgpqD`hAnqJ", "intersections": [],
          "maneuver": {
            "type": "depart", "instruction": "Drive west on East Walnut Street.",
            "bearing_before": 0, "bearing_after": 255, "location": [-93.606301, 41.589454]
          },
          "voiceInstructions": [],
          "bannerInstructions": [{
            "distanceAlongGeometry": 511.1,
            "primary": {
              "type": "turn", "modifier": "left", "text": "East 4th Street",
              "components": [{"type": "text", "text": "East 4th Street"}]
            }
          }]
        },
        {
          "distance": 56.8, "duration": 15.1, "weight": 52.2, "mode": "driving", "driving_side": "right",
          "name": "East 4th Street", "geometry": "ybjinAhkspqD|]cJ", "intersections": [],
          "maneuver": {
            "type": "turn", "modifier": "left", "instruction": "Turn left onto East 4th Street.",
            "bearing_before": 255, "bearing_after": 165, "location": [-93.612229, 41.588285]
          },
          "voiceInstructions": [], "bannerInstructions": []
        },
        {
          "distance": 0, "duration": 0, "weight": 0, "mode": "driving", "driving_side": "right",
          "name": "East 4th Street", "geometry": "{ciinAd`spqD??", "intersections": [],
          "maneuver": {
            "type": "arrive", "instruction": "You have arrived at your destination.",
            "bearing_before": 165, "bearing_after": 0, "location": [-93.612051, 41.58779]
          },
          "voiceInstructions": [], "bannerInstructions": []
        }
      ]
    }]
  }]
}
"""
