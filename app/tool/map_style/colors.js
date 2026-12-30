// The map's colors, from the Kevin Maps design.
const lightColors = {
  land: "#F4ECDF",
  block: "#EBE0D0",
  park: "#D6E5C8",
  water: "#B9DAE5",
  road: "#FFFFFF",
  roadEdge: "#DFD1BE",
  mainRoad: "#FBDDA6",
  mainRoadEdge: "#DDB878",
  label: "#5E473B",
  waterLabel: "#2C5F72",
};

const darkColors = {
  land: "#211915",
  block: "#2A201B",
  park: "#25342A",
  water: "#1B3742",
  road: "#42352D",
  roadEdge: "#15100D",
  mainRoad: "#6A5334",
  mainRoadEdge: "#15100D",
  label: "#D9C4B5",
  waterLabel: "#9CCFE0",
};

/** Colors the ground: land, blocks, parks and water. */
function groundColors(colors) {
  const { land, block, park, water } = colors;
  return {
    background: land,
    earth: land,
    water,
    buildings: block,
    pier: block,
    hospital: block,
    industrial: block,
    school: block,
    pedestrian: block,
    aerodrome: block,
    runway: colors.roadEdge,
    military: block,
    glacier: land,
    sand: land,
    beach: land,
    park_a: park,
    park_b: park,
    wood_a: park,
    wood_b: park,
    scrub_a: park,
    scrub_b: park,
    zoo: park,
    landcover: {
      grassland: land,
      barren: land,
      urban_area: land,
      farmland: land,
      glacier: land,
      scrub: land,
      forest: park,
    },
  };
}

/** Colors the roads, and the same roads on bridges and in tunnels. */
function roadColors(colors) {
  const { road, roadEdge, mainRoad, mainRoadEdge } = colors;
  const roads = {
    other: roadEdge,
    minor_service: road,
    minor_service_casing: roadEdge,
    minor_a: road,
    minor_b: road,
    minor_casing: roadEdge,
    link: mainRoad,
    link_casing: mainRoadEdge,
    major: road,
    major_casing_early: roadEdge,
    major_casing_late: roadEdge,
    highway: mainRoad,
    highway_casing_early: mainRoadEdge,
    highway_casing_late: mainRoadEdge,
    railway: roadEdge,
  };
  for (const place of ["bridges", "tunnel"]) {
    roads[`${place}_other`] = roadEdge;
    roads[`${place}_other_casing`] = roadEdge;
    roads[`${place}_minor`] = road;
    roads[`${place}_minor_casing`] = roadEdge;
    roads[`${place}_link`] = mainRoad;
    roads[`${place}_link_casing`] = mainRoadEdge;
    roads[`${place}_major`] = road;
    roads[`${place}_major_casing`] = roadEdge;
    roads[`${place}_highway`] = mainRoad;
    roads[`${place}_highway_casing`] = mainRoadEdge;
  }
  return roads;
}

/** Colors the names on the map, and the line around their letters. */
function labelColors(colors) {
  const { label, land } = colors;
  return {
    boundaries: label,
    roads_label_minor: label,
    roads_label_minor_halo: land,
    roads_label_major: label,
    roads_label_major_halo: land,
    ocean_label: colors.waterLabel,
    subplace_label: label,
    subplace_label_halo: land,
    city_label: label,
    city_label_halo: land,
    state_label: label,
    state_label_halo: land,
    country_label: label,
    address_label: label,
    address_label_halo: land,
  };
}

/** Returns what the Protomaps style wants to know, for "light" or "dark". */
export function flavorColors(brightness) {
  const colors = brightness === "dark" ? darkColors : lightColors;
  return { ...groundColors(colors), ...roadColors(colors), ...labelColors(colors) };
}
