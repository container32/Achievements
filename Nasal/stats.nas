var DATA_VERSION = 1;

var _filePath = nil;
var _aircraftId = "";
var _fullName = "";
var _allTags = [];
var _typeTags = [];
var _dirty = false;

var _data = {
    data_version: DATA_VERSION,
    stats: {},
};

var _ensureStructure = func() {
    if (typeof(_data) != "hash") {
        _data = { data_version: DATA_VERSION, stats: {} };
    }
    _data.data_version = DATA_VERSION;
    if (!contains(_data, "stats") or typeof(_data.stats) != "hash") {
        _data.stats = {};
    }

    var s = _data.stats;
    foreach (var k; ["takeoff", "landing", "transit_flight", "crash", "crash_in_air"]) {
        if (!contains(s, k) or typeof(s[k]) != "hash") {
            s[k] = { by_aircraft: {}, by_type: {} };
        }
        if (!contains(s[k], "by_aircraft") or typeof(s[k].by_aircraft) != "hash") {
            s[k].by_aircraft = {};
        }
        if (!contains(s[k], "by_type") or typeof(s[k].by_type) != "hash") {
            s[k].by_type = {};
        }
    }

    foreach (var k; ["flight_duration", "flight_distance", "taxi_distance", "aircraft_flown"]) {
        if (!contains(s, k) or typeof(s[k]) != "hash") {
            s[k] = {};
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
        logprint(LOG_WARN, "Failed to load stats.json: ", err[0]);
    }
    _ensureStructure();
};

var save = func(force = false) {
    if (_filePath == nil) return;
    if (!force and !_dirty) return;

    var err = [];
    var content = json.stringify(_data, nil, 4);
    call(func { utils.writeFile(_filePath, content, true); }, [], nil, nil, err);
    if (size(err) == 0) {
        _dirty = false;
    } else {
        logprint(LOG_WARN, "Failed to save stats.json: ", err[0]);
    }
};

var getData = func() {
    return _data;
};

var init = func(storageDir, aircraftId, fullName, allTags, typeTags) {
    _filePath = storageDir ~ "/stats.json";
    _aircraftId = aircraftId;
    _fullName = fullName;
    _allTags = allTags;
    _typeTags = typeTags;
    _dirty = false;
    load();
};

var _incBucket = func(bucket, key) {
    if (!key) return;
    if (!contains(bucket, key) or typeof(bucket[key]) != "hash") {
        bucket[key] = { count: 0 };
    }
    bucket[key].count = (bucket[key].count ?? 0) + 1;
};

var _recordEvent = func(statKey) {
    var cat = _data.stats[statKey];
    _incBucket(cat.by_aircraft, _aircraftId);
    foreach (var t; _typeTags) {
        _incBucket(cat.by_type, t);
    }
    _dirty = true;
};

var recordTakeoff = func() {
    _recordEvent("takeoff");
};

var recordLanding = func(airspeed = nil, vs_fpm = nil) {
    _recordEvent("landing");
    if ((airspeed != nil or vs_fpm != nil) and _aircraftId) {
        var entry = _data.stats.landing.by_aircraft[_aircraftId];
        if (!contains(entry, "data") or typeof(entry.data) != "hash") {
            entry.data = {};
        }
        entry.data[sprintf("%.2f", systime())] = {
            airspeed_kt: airspeed,
            vs_fpm: vs_fpm,
        };
    }
};

var recordTransitFlight = func() {
    _recordEvent("transit_flight");
};

var recordCrash = func(inAir) {
    _recordEvent("crash");
    if (inAir) {
        _recordEvent("crash_in_air");
    }
};

var _addDistanceOrDuration = func(statKey, amount) {
    if (amount <= 0 or !_aircraftId) return;
    var map = _data.stats[statKey];
    map[_aircraftId] = (map[_aircraftId] ?? 0.0) + amount;
    _dirty = true;
};

var addFlightDuration = func(dt) {
    _addDistanceOrDuration("flight_duration", dt);
};

var addFlightDistance = func(distM) {
    _addDistanceOrDuration("flight_distance", distM);
};

var addTaxiDistance = func(distM) {
    _addDistanceOrDuration("taxi_distance", distM);
};

var recordAircraftFlown = func() {
    if (!_aircraftId) return;
    var now = systime();
    var map = _data.stats.aircraft_flown;
    if (!contains(map, _aircraftId) or typeof(map[_aircraftId]) != "hash") {
        map[_aircraftId] = {
            full_name: _fullName,
            tags: _allTags,
            count: 1,
            first: now,
            last: now,
        };
    } else {
        var entry = map[_aircraftId];
        entry.full_name = _fullName;
        entry.tags = _allTags;
        entry.count = (entry.count ?? 0) + 1;
        if (!contains(entry, "first") or entry.first == nil) {
            entry.first = now;
        }
        entry.last = now;
    }
    _dirty = true;
};

var getAircraftId = func() {
    return _aircraftId;
};
