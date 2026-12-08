# From https://wiki.flightgear.org/Catalog_metadata and
# https://gitlab.com/flightgear/fgmeta-python/-/blob/next/src/flightgear/meta/aircraft_catalogs/catalogTags.py

var aircraftTypeTags = [
    "aerobatic",
    "airship",
    "balloon",
    "bizjet",
    "bomber",
    "cargo",
    "carrier",
    "fighter",
    "ga",
    "glider",
    "groundvehicle",
    "helicopter",
    "interceptor",
    "passenger",
    "racer",
    "spaceship",
    "tanker",
    "trainer",
    "transport",
    "ultralight",
    "unpowered",
    "uav",
    "reconnaissance",
    "seacraft",
    "crop-duster",
    "bush-plane",
    "airliner",
];

var manufacturerTags = [
    "airbus", "antonov", "arado", "atr", "avro", "bae", "bell", "bleriot",
    "boeing", "bombardier", "caudron", "cessna", "consolidated", "convair",
    "dassault", "de-havilland", "diamond", "dornier", "douglas", "embraer",
    "eurocopter", "fairchild", "fairey", "focke-wulf", "fokker", "ford",
    "general-dynamics", "gotha", "grob", "grumman", "handley-page", "hawker",
    "heinkel", "hughes", "ilyushin", "junkers", "kawasaki", "lockheed",
    "mc-donnell-douglas", "messerschmitt", "mikoyan-gurevich", "mitsubishi",
    "north-american", "northrop", "pilatus", "piper", "republic", "robin",
    "rockwell", "saab", "short", "sikorsky", "sopwith", "spad", "sukhoi",
    "supermarine", "tupolev", "vickers", "vought", "wright", "yakovlev",
];

var eraTags = [
    "1910s", "1920s", "1930s", "1940s", "1950s", "1960s",
    "1970s", "1980s", "1990s", "2000s", "2010s", "2020s",
    "coldwar", "early-pioneers", "golden-age", "gulfwar1",
    "gulfwar2", "vietnam", "ww1", "ww2",
];

var featureTags = [
    "aerobatic", "airship", "amphibious", "biplane", "canard",
    "castering-wheel", "combat", "delta", "etops", "experimental",
    "fictional", "fixed-gear", "flying-wing", "floats", "glass-cockpit",
    "low-wing", "mid-wing", "high-wing", "h-tail", "hud", "ifr",
    "lifting-body", "pressurised", "prototype", "refuel",
    "retractable-gear", "seaplane", "skis", "stol", "supersonic",
    "supercharger", "turbocharger", "t-tail", "tail-dragger", "tricycle",
    "tail-hook", "triplane", "twin-boom", "v-tail", "variable-geometry",
    "vtol", "wing-fold", "water-drop",
];

var propulsionTags = [
    "afterburner", "diesel", "electric", "jet", "propeller", "piston",
    "radial", "rocket", "single-engine", "supercharged", "turboprop",
    "twin-engine", "triple-engine", "four-engine", "variable-pitch",
    "fixed-pitch",
];

var simFeatureTags = [
    "dual-controls",
    "rembrandt",
    "tow",
    "wildfire",
    "pushback",
];

var tags = [];
foreach (var group; [aircraftTypeTags, manufacturerTags, eraTags, simFeatureTags, propulsionTags, featureTags]) {
    foreach (var t; group) {
        if (!contains(tags, t)) {
            append(tags, t);
        }
    }
}

var skippedTags = [
    "compositor",
    "hdr",
];

var replacedTags = {
    "1-engine":              "single-engine",
    "2-engine":              "twin-engine",
    "2-engines":             "twin-engine",
    "two-engine":            "twin-engine",
    "3-engine":              "triple-engine",
    "3-engines":             "triple-engine",
    "business":              "bizjet",
    "4-engine":              "four-engine",
    "turbocharged":          "turbocharger",
    "aerial-reconnaissance": "reconnaissance",
    "cropduster":            "crop-duster",
    "castering":             "castering-wheel",
    "pressurized":           "pressurised",
    "grob-aircraft":         "grob",
    "motor-glider":          "glider",
    "turbine":               "jet",
    "turbojet":              "jet",
    "hugues":                "hughes",
    "ilyoushin":             "ilyushin",
    "waterdrop":             "water-drop",
    "snowkis":               "skis",
    "floatplane":            "floats",
    "amphibian":             "amphibious",
    "cannard":               "canard",
};

var isValidTag = func(maybeTag) {
    if (maybeTag == nil) return false;
    return contains(tags, maybeTag);
};

var isAircraftTypeTag = func(tag) {
    if (tag == nil) return false;
    return contains(aircraftTypeTags, tag);
};

var fixupTag = func(invalidTag) {
    if (invalidTag == nil) return nil;
    var t = string.lc(invalidTag);

    if (contains(skippedTags, t)) {
        return nil;
    } elsif (contains(tags, t)) {
        return t;
    } elsif (contains(replacedTags, t)) {
        return replacedTags[t];
    }
    return nil;
};
