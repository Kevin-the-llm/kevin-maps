// Writes assets/map/light.json and dark.json.
//
//   cd app/tool/map_style && npm ci && npm run build
//
// The app puts the server's address in place of {server}.
import { mkdirSync, writeFileSync } from "node:fs";
import { layers, namedFlavor } from "@protomaps/basemaps";
import { flavorColors } from "./colors.js";

const outputFolder = new URL("../../assets/map/", import.meta.url);
// Overture is here too, because the places that a search finds come from it.
const credit = [
  '<a href="https://www.openstreetmap.org/copyright">© OpenStreetMap</a>',
  '<a href="https://protomaps.com">Protomaps</a>',
  '<a href="https://docs.overturemaps.org/attribution/">Overture</a>',
].join(" ");

function makeStyle(brightness) {
  const flavor = { ...namedFlavor(brightness), ...flavorColors(brightness) };
  return {
    version: 8,
    sources: {
      map: {
        type: "vector",
        tiles: ["{server}/v1/map/tiles/{z}/{x}/{y}"],
        minzoom: 0,
        maxzoom: 15,
        attribution: credit,
      },
    },
    sprite: `{server}/v1/map/sprites/${brightness}`,
    glyphs: "{server}/v1/map/fonts/{fontstack}/{range}.pbf",
    layers: layers("map", flavor, { lang: "en" }),
  };
}

mkdirSync(outputFolder, { recursive: true });
for (const brightness of ["light", "dark"]) {
  const style = JSON.stringify(makeStyle(brightness), null, 1);
  writeFileSync(new URL(`${brightness}.json`, outputFolder), `${style}\n`);
}
