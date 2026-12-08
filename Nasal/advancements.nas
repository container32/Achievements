var DATA_VERSION = 1;

var _filePath = nil;
var _allTags = [];
var _typeTags = [];
var _dirty = false;

var _biomeIds = [];
var _materialToBiome = {};

var _data = {
    data_version: DATA_VERSION,
    advancements: {},
};

var _loadBiomes = func(biomesPath) {
    _biomeIds = [];
    _materialToBiome = {};

    var err = [];
    var raw = call(func { return io.readfile(biomesPath); }, [], nil, nil, err);
    if (size(err) > 0 or raw == nil) {
        logprint(LOG_WARN, "Failed to read biomes.json from ", biomesPath);
        return;
    }

    var parsed = json.parse(raw);
    if (typeof(parsed) != "hash" or !contains(parsed, "biomes")) return;

    foreach (var biome; parsed.biomes) {
        append(_biomeIds, biome.id);
        foreach (var mat; biome.materials) {
            _materialToBiome[mat] = biome.id;
        }
    }
};

var _ensureAdvEntry = func(advMap, key) {
    if (!contains(advMap, key) or typeof(advMap[key]) != "hash") {
        advMap[key] = { done: false };
    } elsif (!contains(advMap[key], "done")) {
        advMap[key].done = false;
    }
};

var _ensureStructure = func() {
    if (typeof(_data) != "hash") {
        _data = { data_version: DATA_VERSION, advancements: {} };
    }
    _data.data_version = DATA_VERSION;
    if (!contains(_data, "advancements") or typeof(_data.advancements) != "hash") {
        _data.advancements = {};
    }

    var adv = _data.advancements;

    foreach (var t; catalog_tags.aircraftTypeTags) {
        foreach (var prefix; ["takeoff", "landing", "transit_flight", "long_distance_cruise", "taxi"]) {
            _ensureAdvEntry(adv, prefix ~ "/" ~ t);
        }
    }

    foreach (var key; ["space/astronaut", "space/into_orbit", "space/survive_reentry"]) {
        _ensureAdvEntry(adv, key);
    }

    if (!contains(adv, "adventuring_time") or typeof(adv.adventuring_time) != "hash") {
        adv.adventuring_time = { done: false, criteria: {} };
    }
    if (!contains(adv.adventuring_time, "done")) {
        adv.adventuring_time.done = false;
    }
    if (!contains(adv.adventuring_time, "criteria") or typeof(adv.adventuring_time.criteria) != "hash") {
        adv.adventuring_time.criteria = {};
    }
    foreach (var biomeId; _biomeIds) {
        if (!contains(adv.adventuring_time.criteria, biomeId)) {
            adv.adventuring_time.criteria[biomeId] = false;
        }
    }
};

var load = func() {
    if (_filePath == nil) return;
    var err = [];
    var raw = call(func {
            if (io.stat(_filePath)) {
                return io.readfile(_filePath);
            }
            return nil;
        }, [], nil, nil, err);
    if (size(err) == 0 and raw != nil and size(raw) > 0) {
        var parsed = call(func { return json.parse(raw); }, [], nil, nil, err);
        if (size(err) == 0 and typeof(parsed) == "hash") {
            _data = parsed;
        }
    } 
    if (size(err)) {
        logprint(LOG_WARN, "Failed to load advancements.json: ", err[0]);
    }
    _ensureStructure();
};

var save = func(force = false) {
    if (_filePath == nil) return;
    if (!force and !_dirty) return;

    var err = [];
    var content = json.stringify(_data, nil, 4);
    call(func { utils.writeFile(_filePath, content); }, [], nil, nil, err);
    if (size(err) == 0) {
        _dirty = false;
    } else {
        logprint(LOG_WARN, "Failed to save advancements.json: ", err[0]);
    }
};

var init = func(storageDir, biomesPath, allTags, typeTags) {
    _filePath = storageDir ~ "/advancements.json";
    _allTags = allTags;
    _typeTags = typeTags;
    _dirty = false;
    _loadBiomes(biomesPath);
    load();
};

var hasTag = func(tag) {
    return contains(_allTags, tag);
};

var isDone = func(id) {
    var adv = _data.advancements;
    if (!contains(adv, id)) return false;
    return adv[id].done;
};

var unlock = func(id) {
    var adv = _data.advancements;
    if (!contains(adv, id)) {
        adv[id] = { done: false };
    }
    if (adv[id].done) return;

    adv[id].done = true;
    _dirty = true;
    screen.log.write("Advancement Unlocked: " ~ id);
};

var unlockForCurrentTypes = func(prefix) {
    foreach (var t; _typeTags) {
        unlock(prefix ~ "/" ~ t);
    }
};

var recordBiomeMaterials = func(materialNames) {
    if (materialNames == nil or typeof(materialNames) != "vector") return;
    var adv = _data.advancements.adventuring_time;
    var criteria = adv.criteria;
    var updated = false;

    foreach (var mat; materialNames) {
        if (contains(_materialToBiome, mat)) {
            var biomeId = _materialToBiome[mat];
            if (!contains(criteria, biomeId) or !criteria[biomeId]) {
                criteria[biomeId] = true;
                updated = true;
                _dirty = true;
            }
        }
    }

    if (updated and !adv.done and size(_biomeIds) > 0) {
        var allVisited = true;
        foreach (var biomeId; _biomeIds) {
            if (!contains(criteria, biomeId) or !criteria[biomeId]) {
                allVisited = false;
                break;
            }
        }
        if (allVisited) {
            unlock("adventuring_time");
        }
    }
};
