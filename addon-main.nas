var _addon_version = nil;
var _self = caller(0)[0];
var _modules = ["json", "utils", "crash_detect", "catalog_tags", "stats", "advancements", "aircraft_state", "dialog"]; # listing directories is not supported currently

var _saveTimer = nil;
var _fdmListener = nil;
var _storageDir = nil;

var _loadNasal = func(file, module, target_ns) {
    var name = "__temp_ns_" ~ module;
    io.load_nasal(file, name);
    target_ns[module] = globals[name];
    delete(globals, name);
};

var _loadModules = func(basePath, modules, target_ns) {
    foreach (var mod; modules) {
        if (!contains(globals, mod)) {
            _loadNasal(basePath ~ "/Nasal/" ~ mod ~ ".nas", mod, target_ns);
        }
    }
    foreach (var name; modules) {
        foreach (var mod; modules) {
            if (mod != name and !contains(target_ns[name], mod)) {
                target_ns[name][mod] = target_ns[mod];
            }
        }
    }
};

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
    _loadModules(addon.basePath, _modules, _self);

    var aircraftId = getprop("/sim/aircraft") ?? "unknown";
    var fullName = getprop("/sim/description") ?? aircraftId;
    var (allTags, typeTags) = _collectAircraftTags();

    var biomesPath = addon.basePath ~ "/data/biomes.json";
    var localizedTagsPath = addon.basePath ~ "/data/localized_tags.json";
    stats.init(_storageDir, aircraftId, fullName, allTags, typeTags);
    advancements.init(_storageDir, biomesPath, localizedTagsPath, allTags, typeTags);
    dialog.init(_storageDir, biomesPath);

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
