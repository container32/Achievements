var STATE_GROUND = 0;
var STATE_AIRBORNE = 1;

var EARTH_RADIUS_M = 6371000.0;
var EARTH_MU = 3.986004418e14;
var EARTH_OMEGA = 7.2921159e-5;

var TICK_INTERVAL = 0.1;
var MAX_LANDING_VS_FPM = 600.0;
var TAXIWAY_UNLOCK_M = 500.0;
var LONG_DISTANCE_CRUISE_M = 185200.0;
var LONG_DISTANCE_SPACEFLIGHT_M = 20000000.0; # near half the circumference
var TELEPORT_THRESHOLD_M = 20000.0;
var BIOME_CHECK_TICKS = 10;

var SPACE_ASTRONAUT_ALT_M = 80000.0;
var SPACE_ASTRONAUT_DURATION_S = 180.0;
var SPACE_ORBIT_ALT_M = 120000.0;
var SPACE_REENTRY_START_ALT_M = 100000.0;
var SPACE_REENTRY_START_SPEED_MPS = 6000.0;
var SPACE_REENTRY_END_ALT_M = 20000.0;

var _timer = nil;
var _state = STATE_GROUND;
var _startedInAir = false;
var _takeoffAirportId = nil;
var _prevCrashed = false;
var _prevVsFpm = 0.0;
var _lastLat = nil;
var _lastLon = nil;
var _lastSimTime = nil;
var _isSpaceship = nil;

var _taxiwayDistM = 0.0;
var _flightCruiseDistM = 0.0;
var _spaceTimeAbove80Km = 0.0;
var _reentryArmed = false;
var _tickCount = 0;

var _calcDistanceM = func(lat1, lon1, lat2, lon2) {
    var c1 = geo.Coord.new();
    var c2 = geo.Coord.new();
    c1.set_latlon(lat1, lon1);
    c2.set_latlon(lat2, lon2);
    return c1.distance_to(c2);
};

var _checkSpaceAdvancements = func(dt, lat, altM, crashed) {
    if (!_isSpaceship) return;

    if (crashed) {
        _spaceTimeAbove80Km = 0.0;
        _reentryArmed = false;
        return;
    }

    # space/astronaut: fly above 80 km for 3 minutes
    if (!advancements.isDone("space/astronaut")) {
        if (altM >= SPACE_ASTRONAUT_ALT_M) {
            _spaceTimeAbove80Km += dt;
            if (_spaceTimeAbove80Km >= SPACE_ASTRONAUT_DURATION_S) {
                advancements.unlock("space/astronaut");
            }
        } else {
            _spaceTimeAbove80Km = 0.0;
        }
    }

    var vnFps = getprop("/velocities/speed-north-fps");
    var veFps = getprop("/velocities/speed-east-fps");
    var vdFps = getprop("/velocities/speed-down-fps");
    if (vnFps == nil or veFps == nil or vdFps == nil) return;

    var r = EARTH_RADIUS_M + altM;
    var vn = vnFps * FT2M;
    var ve = veFps * FT2M + EARTH_OMEGA * r * math.cos(lat * D2R);
    var vd = vdFps * FT2M;
    var v2 = vn * vn + ve * ve + vd * vd;
    var speedMps = math.sqrt(v2);

    # space/into_orbit: periapsis, apoapsis, and current altitude all above 120 km
    if (!advancements.isDone("space/into_orbit") and altM > SPACE_ORBIT_ALT_M) {
        var energy = 0.5 * v2 - EARTH_MU / r;
        if (energy < 0.0) {
            var a = -EARTH_MU / (2.0 * energy);
            var hSq = r * r * (vn * vn + ve * ve);
            var eSq = math.max(0.0, 1.0 + (2.0 * energy * hSq) / (EARTH_MU * EARTH_MU));
            var e = math.sqrt(eSq);
            var periapsisAlt = a * (1.0 - e) - EARTH_RADIUS_M;
            var apoapsisAlt = a * (1.0 + e) - EARTH_RADIUS_M;
            if (periapsisAlt > SPACE_ORBIT_ALT_M and apoapsisAlt > SPACE_ORBIT_ALT_M) {
                advancements.unlock("space/into_orbit");
            }
        }
    }

    # space/survive_reentry: start above 110 km at > 6 km/s, descend below 20 km without crashing
    if (!advancements.isDone("space/survive_reentry")) {
        if (altM > SPACE_REENTRY_START_ALT_M and speedMps > SPACE_REENTRY_START_SPEED_MPS) {
            _reentryArmed = true;
        } elsif (_reentryArmed and altM < SPACE_REENTRY_END_ALT_M) {
            advancements.unlock("space/survive_reentry");
            _reentryArmed = false;
        }
    }
};

var _checkBiomes = func(lat, lon) {
    if (advancements.isDone("adventuring_time")) return;
    var info = geodinfo(lat, lon);
    if (info == nil or size(info) < 2 or info[1] == nil) return;
    if (contains(info[1], "names")) {
        advancements.recordBiomeMaterials(info[1].names);
    }
};

var isSpaceship = func() {
    return advancements.hasTag("spaceship") and 
        !contains(["ufo", "mibs", "bluebird"], stats.getAircraftId());
};

var resetSession = func() {
    var onGround = utils.isOnGround();
    _state = onGround ? STATE_GROUND : STATE_AIRBORNE;
    _startedInAir = !onGround;
    _takeoffAirportId = nil;
    _prevCrashed = crash_detect.isCrashed();
    _prevVsFpm = (getprop("/velocities/vertical-speed-fps") ?? 0.0) * 60.0;
    _lastLat = getprop("/position/latitude-deg");
    _lastLon = getprop("/position/longitude-deg");
    _lastSimTime = getprop("/sim/time/elapsed-sec");
    _isSpaceship = isSpaceship();

    _taxiwayDistM = 0.0;
    _flightCruiseDistM = 0.0;
    _spaceTimeAbove80Km = 0.0;
    _reentryArmed = false;
    _tickCount = 0;
    crash_detect.reset();
};

var _tick = func() {
    var lat = getprop("/position/latitude-deg");
    var lon = getprop("/position/longitude-deg");
    var altFt = getprop("/position/altitude-ft");
    var simTime = getprop("/sim/time/elapsed-sec");
    if (lat == nil or lon == nil or altFt == nil) return;

    var dt = TICK_INTERVAL;
    if (simTime != nil and _lastSimTime != nil) {
        var delta = simTime - _lastSimTime;
        if (delta >= 0.0 and delta < 5.0) {
            dt = delta;
        }
    }
    _lastSimTime = simTime;

    var stepDistM = 0.0;
    if (_lastLat != nil and _lastLon != nil) {
        var d = _calcDistanceM(_lastLat, _lastLon, lat, lon);
        if (d <= TELEPORT_THRESHOLD_M) {
            stepDistM = d;
        }
    }
    _lastLat = lat;
    _lastLon = lon;

    var crashed = crash_detect.isCrashed();
    var onGround = utils.isOnGround();
    var vsFpm = (getprop("/velocities/vertical-speed-fps") ?? 0.0) * 60.0;

    if (crashed and !_prevCrashed) {
        stats.recordCrash(_state == STATE_AIRBORNE or !onGround);
        _taxiwayDistM = 0.0;
        _flightCruiseDistM = 0.0;
    }

    # State machine transitions
    if (_state == STATE_GROUND and !onGround) {
        _state = STATE_AIRBORNE;
        _taxiwayDistM = 0.0;
        _flightCruiseDistM = 0.0;

        if (!crashed and utils.isOnRunway(lat, lon)) {
            var ap = airportinfo();
            _takeoffAirportId = (ap != nil) ? ap.id : nil;
            _startedInAir = false;
            stats.recordTakeoff();
            advancements.unlockForCurrentTypes("takeoff");
        } else {
            _takeoffAirportId = nil;
        }
    } elsif (_state == STATE_AIRBORNE and onGround) {
        _state = STATE_GROUND;

        var validLanding = (!crashed and utils.isOnRunway(lat, lon) and math.abs(_prevVsFpm) <= MAX_LANDING_VS_FPM);
        if (validLanding) {
            var airspeed = getprop("/velocities/airspeed-kt");
            stats.recordLanding(airspeed, _prevVsFpm);
            advancements.unlockForCurrentTypes("landing");

            var landingAp = airportinfo();
            if (!_startedInAir and _takeoffAirportId != nil and landingAp != nil and landingAp.id != _takeoffAirportId) {
                stats.recordTransitFlight();
                advancements.unlockForCurrentTypes("transit_flight");
            }
        }

        _takeoffAirportId = nil;
        _startedInAir = false;
        _flightCruiseDistM = 0.0;
    }

    # Accumulate flight/taxi metrics and check continuous conditions
    if (!crashed) {
        if (_state == STATE_AIRBORNE) {
            stats.addFlightDuration(dt);
            stats.addFlightDistance(stepDistM);

            _flightCruiseDistM += stepDistM;
            if (_isSpaceship ? _flightCruiseDistM >= LONG_DISTANCE_SPACEFLIGHT_M
                : _flightCruiseDistM >= LONG_DISTANCE_CRUISE_M) {
                advancements.unlockForCurrentTypes("long_distance_cruise");
            }

            _tickCount += 1;
            if (_tickCount >= BIOME_CHECK_TICKS) {
                _tickCount = 0;
                _checkBiomes(lat, lon);
            }
        } else {
            stats.addTaxiDistance(stepDistM);
            if (utils.isOnTaxiway(lat, lon)) {
                _taxiwayDistM += stepDistM;
                if (_taxiwayDistM >= TAXIWAY_UNLOCK_M) {
                    advancements.unlockForCurrentTypes("taxi");
                }
            } else {
                _taxiwayDistM = 0.0;
            }
        }
    }

    _checkSpaceAdvancements(dt, lat, altFt * FT2M, crashed);

    _prevCrashed = crashed;
    _prevVsFpm = vsFpm;
};

var start = func() {
    resetSession();
    if (_timer == nil) {
        _timer = maketimer(TICK_INTERVAL, _tick);
        _timer.simulatedTime = true;
    }
    _timer.start();
    crash_detect.start();
};

var stop = func() {
    if (_timer != nil) {
        _timer.stop();
    }
    crash_detect.stop();
};
