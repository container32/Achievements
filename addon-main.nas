var _addon_version = nil;
var _modules = ["json", "utils", "crash_detect", "catalog_tags", "stats", "advancements", "aircraft_state"]; # listing directories is not supported currently

var _saveTimer = nil;
var _fdmListener = nil;
var _storageDir = nil;

var _collectAircraftTags = func() {
    var allTags = [];
    var typeTags = [];

    var tagsNode = props.globals.getNode("/sim/tags", false);
    if (tagsNode != nil) {
        foreach (var child; tagsNode.getChildren("tag")) {
            var rawTag = child.getValue();
            var fixed = catalog_tags.fixupTag(rawTag);
            if (fixed != nil) {
                if (!contains(allTags, fixed)) {
                    append(allTags, fixed);
                }
                if (catalog_tags.isAircraftTypeTag(fixed) and !contains(typeTags, fixed)) {
                    append(typeTags, fixed);
                }
            }
        }
    }

    return [allTags, typeTags];
};

var _saveAll = func(force = false) {
    stats.save(force);
    advancements.save(force);
};

var main = func(addon) {
    _storageDir = addon.createStorageDir();

    foreach (var mod; _modules) {
        if (!contains(globals, mod)) {
            io.load_nasal(addon.basePath ~ "/Nasal/" ~ mod ~ ".nas", mod);
        }
    }

    var aircraftId = getprop("/sim/aircraft") ?? "unknown";
    var fullName = getprop("/sim/description") ?? aircraftId;
    var (allTags, typeTags) = _collectAircraftTags();

    stats.init(_storageDir, aircraftId, fullName, allTags, typeTags);
    advancements.init(_storageDir, addon.basePath ~ "/data/biomes.json", allTags, typeTags);

    stats.recordAircraftFlown();
    _saveAll(true);

    _saveTimer = maketimer(30, func {
        _saveAll(false);
    });
    _saveTimer.start();

    if (getprop("/sim/signals/fdm-initialized")) {
        aircraft_state.start();
    }
    _fdmListener = setlistener("/sim/signals/fdm-initialized", func {
        aircraft_state.start();
    });

    _addon_version = addon.version.str();
    logprint(LOG_INFO, addon.name, " Add-on initialized from path ", addon.basePath);
};

var unload = func(addon) {
    if (_fdmListener != nil) {
        removelistener(_fdmListener);
        _fdmListener = nil;
    }
    if (_saveTimer != nil) {
        _saveTimer.stop();
        _saveTimer = nil;
    }

    aircraft_state.stop();
    _saveAll(true);

    logprint(LOG_INFO, addon.name, " Add-on unloaded");
};
