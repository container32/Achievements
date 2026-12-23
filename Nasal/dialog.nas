var _storageDir = nil;
var _biomesPath = nil;
var _biomeNames = {};
var _biomeOrder = [];

var _achDialog = nil;
var _statsDialog = nil;

var init = func(storageDir, biomesPath) {
    _storageDir = storageDir;
    _biomesPath = biomesPath;
    _loadBiomes();
};

var _loadBiomes = func() {
    _biomeNames = {};
    _biomeOrder = [];
    if (_biomesPath == nil) return;

    var err = [];
    var raw = call(func { return io.readfile(_biomesPath); }, [], nil, nil, err);
    if (size(err) > 0 or raw == nil or size(raw) == 0) return;

    var parseErr = [];
    var parsed = call(func { return json.parse(raw); }, [], nil, nil, parseErr);
    if (size(parseErr) > 0 or typeof(parsed) != "hash" or !contains(parsed, "biomes")) return;

    foreach (var b; parsed.biomes) {
        _biomeNames[b.id] = b.name;
        append(_biomeOrder, b.id);
    }
};

var _loadAdvancements = func() {
    var data = advancements.getData();
    if (typeof(data) == "hash") {
        if (contains(data, "advancements") and typeof(data.advancements) == "hash") {
            return data.advancements;
        }
        return data;
    }
    return {};
};

var _loadStats = func() {
    var data = stats.getData();
    if (typeof(data) == "hash") {
        if (contains(data, "stats") and typeof(data.stats) == "hash") {
            return data.stats;
        }
        return data;
    }
    return {};
};

var _sortedKeys = func(h) {
    if (typeof(h) != "hash") return [];
    return sort(keys(h), cmp);
};

var _sortedNumericKeysDesc = func(h) {
    if (typeof(h) != "hash") return [];
    return sort(keys(h), func(a, b) {
        var na = num(a) ?? 0.0;
        var nb = num(b) ?? 0.0;
        return na == nb ? 0 : (na > nb ? -1 : 1);
    });
};

var _formatTimestamp = func(ts) {
    var days = math.floor(ts / 86400);
    var sec_of_day = math.floor(ts - days * 86400);

    var hour = int(sec_of_day / 3600);
    var min  = int(math.fmod(sec_of_day, 3600) / 60);
    var sec  = int(math.fmod(sec_of_day, 60));

    # Days since 1970-01-01 -> Gregorian YYYY-MM-DD (Howard Hinnant's civil_from_days)
    var z   = days + 719468;
    var era = math.floor((z >= 0 ? z : z - 146096) / 146097);
    var doe = z - era * 146097;
    var yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365);
    var y   = yoe + era * 400;
    var doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100));
    var mp  = math.floor((5 * doy + 2) / 153);
    var d   = doy - math.floor((153 * mp + 2) / 5) + 1;
    var m   = mp + (mp < 10 ? 3 : -9);
    y += (m <= 2);

    return sprintf("%04d-%02d-%02d %02d:%02d:%02d UTC", y, m, d, hour, min, sec);
};

var _formatDuration = func(seconds) {
    var total = int(seconds ?? 0);
    var h = int(total / 3600);
    var m = int(math.mod(total, 3600) / 60);
    var s = math.mod(total, 60);
    if (h > 0) return sprintf("%dh %02dm %02ds", h, m, s);
    if (m > 0) return sprintf("%dm %02ds", m, s);
    return sprintf("%ds", s);
};

var _formatDistance = func(meters) {
    var m = meters ?? 0.0;
    if (m < 1000.0) {
        return sprintf("%.1f m", m);
    }
    return sprintf("%.2f km (%.2f Nm)", m / 1000.0, m / 1852.0);
};

var _createScrollTab = func(tabs, id, label, width, height) {
    var tabLayout = canvas.VBoxLayout.new();

    var scroll = canvas.gui.widgets.ScrollArea.new(tabs.getContent(), canvas.style, {});
    scroll.setSizeHint([width, height]);
    tabLayout.addItem(scroll, 1);

    var scrollLayout = canvas.VBoxLayout.new();
    scrollLayout.setSpacing(4);
    scrollLayout.setContentsMargin(8);
    scroll.setLayout(scrollLayout);

    tabs.addTab(id, label, tabLayout);

    return [scroll.getContent(), scrollLayout];
};

var _addSectionHeader = func(parent, layout, title) {
    var hr = canvas.gui.widgets.HorizontalRule.new(parent, canvas.style, {});
    hr.setText(title);
    layout.addItem(hr);
};

var _addLabelRow = func(parent, layout, text, bgColor = nil) {
    var lbl = canvas.gui.widgets.Label.new(parent, canvas.style, {});
    lbl.setText(text);
    lbl.setMaximumSize([16777215, 24]);
    if (bgColor != nil) {
        lbl.setBackground(bgColor);
    }
    layout.addItem(lbl);
    return lbl;
};

var _addStatusRow = func(parent, layout, label, done) {
    var row = canvas.HBoxLayout.new();
    row.setSpacing(8);

    var badge = canvas.gui.widgets.Label.new(parent, canvas.style, {});
    badge.setFixedSize(64, 22);
    badge.setText(done ? "[DONE]" : "[    ]");
    badge.setMaximumSize([16777215, 24]);
    if (done) {
        badge.setColor("#1e7e1e");
    }

    var textLbl = canvas.gui.widgets.Label.new(parent, canvas.style, {});
    textLbl.setText(label);
    textLbl.setMaximumSize([16777215, 24]);

    row.addItem(badge);
    row.addItem(textLbl);
    row.addStretch();
    layout.addItem(row);
};

var _collectPrefixKeys = func(advMap, prefix) {
    var result = [];
    var fullPrefix = prefix ~ "/";
    var prefixLen = size(fullPrefix);
    foreach (var k; _sortedKeys(advMap)) {
        if (size(k) > prefixLen and substr(k, 0, prefixLen) == fullPrefix) {
            append(result, k);
        }
    }
    return result;
};

var AchievementsDialog = {
    new: func(width = 620, height = 480) {
        var m = {
            parents: [AchievementsDialog],
            window: canvas.Window.new([width, height], "dialog"),
        };

        m.window.set("title", "Achievements")
                .setBool("resize", true);

        var self = m;
        var origWinDel = m.window.del;
        m.window.del = func() {
            if (_achDialog == self) {
                _achDialog = nil;
            }
            call(origWinDel, [], me);
        };

        m.root = m.window.getCanvas(true)
                        .set("background", canvas.style.getColor("bg_color"))
                        .createGroup();

        m.vbox = canvas.VBoxLayout.new();
        m.vbox.setContentsMargin(8);
        m.vbox.setSpacing(6);
        m.window.setLayout(m.vbox);

        var advMap = _loadAdvancements();

        m.tabs = canvas.gui.widgets.TabWidget.new(m.root, canvas.style, {
            "tabs-closeable": false,
        });
        m.vbox.addItem(m.tabs, 1);

        var scrollW = width - 40;
        var scrollH = height - 100;

        # 1. Takeoff tab
        var (p1, l1) = _createScrollTab(m.tabs, "takeoff", "Takeoff", scrollW, scrollH);
        _populateTypeAdvancements(p1, l1, advMap, "takeoff", "Takeoff by Aircraft Type");
        l1.addStretch();

        # 2. Flight tab (transit_flight & long_distance_cruise)
        var (p2, l2) = _createScrollTab(m.tabs, "flight", "Flight", scrollW, scrollH);
        _populateTypeAdvancements(p2, l2, advMap, "transit_flight", "Transit Flight");
        _populateTypeAdvancements(p2, l2, advMap, "long_distance_cruise", "Long Distance Cruise");
        l2.addStretch();

        # 3. Landing tab
        var (p3, l3) = _createScrollTab(m.tabs, "landing", "Landing", scrollW, scrollH);
        _populateTypeAdvancements(p3, l3, advMap, "landing", "Landing by Aircraft Type");
        l3.addStretch();

        # 4. Misc tab (taxi, space, adventuring_time)
        var (p4, l4) = _createScrollTab(m.tabs, "misc", "Misc", scrollW, scrollH);
        _populateTypeAdvancements(p4, l4, advMap, "taxi", "Taxiway");

        _populateTypeAdvancements(p4, l4, advMap, "space", "Spaceflight");

        _addSectionHeader(p4, l4, "Other");
        if (contains(advMap, "adventuring_time")) {
            _addStatusRow(p4, l4, "adventuring time", advMap.adventuring_time.done);
        }
        l4.addStretch();

        # Bottom Close button
        var btnRow = canvas.HBoxLayout.new();
        btnRow.addStretch();
        var closeBtn = canvas.gui.widgets.Button.new(m.root, canvas.style, {})
            .setText("Close")
            .setFixedSize(96, 28)
            .listen("clicked", func { m.del(); });
        btnRow.addItem(closeBtn);
        m.vbox.addItem(btnRow);

        var hint = m.vbox.sizeHint();
        m.window.setSize([math.max(width, hint[0]), math.max(height, hint[1])]);

        return m;
    },

    del: func() {
        me.window.del();
    },
};

var _populateTypeAdvancements = func(parent, layout, advMap, prefix, title) {
    var keysList = _collectPrefixKeys(advMap, prefix);
    var doneCount = 0;
    foreach (var k; keysList) {
        if (advMap[k].done) doneCount += 1;
    }

    _addSectionHeader(parent, layout, sprintf("%s (%d / %d)", title, doneCount, size(keysList)));
    if (size(keysList) == 0) {
        _addLabelRow(parent, layout, "No entries.");
        return;
    }

    foreach (var k; keysList) {
        _addStatusRow(parent, layout, advancements.localizeAdvancement(k), advMap[k].done);
    }
};

var _populateCountSection = func(data, parent, layout, name, title) {
    _addSectionHeader(parent, layout, title);

    if (!contains(data, name) or typeof(data[name]) != "hash") {
        _addLabelRow(parent, layout, "No data.");
        return;
    }
    bucket = data[name];
    aircraft_flown = contains(data, "aircraft_flown") ? data["aircraft_flown"] : {};

    var byAc = contains(bucket, "by_aircraft") and typeof(bucket.by_aircraft) == "hash"
        ? bucket.by_aircraft : {};
    var byType = contains(bucket, "by_type") and typeof(bucket.by_type) == "hash"
        ? bucket.by_type : {};

    _addLabelRow(parent, layout, "By Aircraft:");
    var acKeys = _sortedKeys(byAc);
    if (size(acKeys) == 0) {
        _addLabelRow(parent, layout, "  (none)");
    } else {
        foreach (var ac; acKeys) {
            var cnt = contains(byAc[ac], "count") ? byAc[ac].count : 0;
            var aircraftName = contains(aircraft_flown, ac) ? aircraft_flown[ac].full_name : ac;
            _addLabelRow(parent, layout, sprintf("  %s: %d", aircraftName, cnt));
        }
    }

    _addLabelRow(parent, layout, "By Type:");
    var typeKeys = _sortedKeys(byType);
    if (size(typeKeys) == 0) {
        _addLabelRow(parent, layout, "  (none)");
    } else {
        foreach (var t; typeKeys) {
            var cnt = contains(byType[t], "count") ? byType[t].count : 0;
            _addLabelRow(parent, layout, sprintf("  %s: %d", advancements.localizeTag(t), cnt));
        }
    }
};

var StatsDialog = {
    new: func(width = 640, height = 500) {
        var m = {
            parents: [StatsDialog],
            window: canvas.Window.new([width, height], "dialog"),
        };

        m.window.set("title", "Statistics")
                .setBool("resize", true);

        var self = m;
        var origWinDel = m.window.del;
        m.window.del = func() {
            if (_statsDialog == self) {
                _statsDialog = nil;
            }
            call(origWinDel, [], me);
        };

        m.root = m.window.getCanvas(true)
                        .set("background", canvas.style.getColor("bg_color"))
                        .createGroup();

        m.vbox = canvas.VBoxLayout.new();
        m.vbox.setContentsMargin(8);
        m.vbox.setSpacing(6);
        m.window.setLayout(m.vbox);

        var s = _loadStats();

        m.tabs = canvas.gui.widgets.TabWidget.new(m.root, canvas.style, {
            "tabs-closeable": false,
        });
        m.vbox.addItem(m.tabs, 1);

        var scrollW = width - 40;
        var scrollH = height - 100;

        # 1. Takeoff tab
        var (p1, l1) = _createScrollTab(m.tabs, "takeoff", "Takeoff", scrollW, scrollH);
        _populateCountSection(s, p1, l1, "takeoff", "Takeoffs");
        l1.addStretch();

        # 2. Flight tab (flight_distance, flight_duration, transit_flight)
        var (p2, l2) = _createScrollTab(m.tabs, "flight", "Flight", scrollW, scrollH);
        var aircraft_flown = contains(s, "aircraft_flown") ? s["aircraft_flown"] : {};

        _addSectionHeader(p2, l2, "Flight Distance");
        var fDist = contains(s, "flight_distance") and typeof(s.flight_distance) == "hash"
            ? s.flight_distance : {};
        var fDistKeys = _sortedKeys(fDist);
        if (size(fDistKeys) == 0) {
            _addLabelRow(p2, l2, "  (none)");
        } else {
            foreach (var ac; fDistKeys) {
                var aircraftName = contains(aircraft_flown, ac) ? aircraft_flown[ac].full_name : ac;
                _addLabelRow(p2, l2, sprintf(" %s: %s", aircraftName, _formatDuration(fDist[ac])));
            }
        }

        _addSectionHeader(p2, l2, "Flight Duration");
        var fDur = contains(s, "flight_duration") and typeof(s.flight_duration) == "hash"
            ? s.flight_duration : {};
        var fDurKeys = _sortedKeys(fDur);
        if (size(fDurKeys) == 0) {
            _addLabelRow(p2, l2, "  (none)");
        } else {
            foreach (var ac; fDurKeys) {
                var aircraftName = contains(aircraft_flown, ac) ? aircraft_flown[ac].full_name : ac;
                _addLabelRow(p2, l2, sprintf(" %s: %s", aircraftName, _formatDuration(fDur[ac])));
            }
        }

        _populateCountSection(s, p2, l2, "transit_flight", "Transit Flights");
        l2.addStretch();

        # 3. Landing tab (counts + per-landing vs_fpm / airspeed_kt)
        var (p3, l3) = _createScrollTab(m.tabs, "landing", "Landing", scrollW, scrollH);
        _populateCountSection(s, p3, l3, "landing", "Landings");

        _addSectionHeader(p3, l3, "Landing Records");
        var landingBucket = contains(s, "landing") ? s.landing : nil;
        var hasRecords = false;
        if (typeof(landingBucket) == "hash" and contains(landingBucket, "by_aircraft")
            and typeof(landingBucket.by_aircraft) == "hash") {
            foreach (var ac; _sortedKeys(landingBucket.by_aircraft)) {
                var entry = landingBucket.by_aircraft[ac];
                if (typeof(entry) == "hash" and contains(entry, "data")
                    and typeof(entry.data) == "hash" and size(entry.data) > 0) {
                    hasRecords = true;
                    var aircraftName = contains(aircraft_flown, ac) ? aircraft_flown[ac].full_name : ac;
                    _addLabelRow(p3, l3, aircraftName ~ ":");
                    foreach (var ts; _sortedNumericKeysDesc(entry.data)) {
                        var rec = entry.data[ts];
                        var vs = contains(rec, "vs_fpm") ? rec.vs_fpm : 0.0;
                        var ias = contains(rec, "airspeed_kt") ? rec.airspeed_kt : 0.0;
                        var time = _formatTimestamp(num(ts));
                        _addLabelRow(
                            p3,
                            l3,
                            sprintf("  [%s] VS: %.1f fpm | IAS: %.1f kt", time, vs, ias)
                        );
                    }
                }
            }
        }
        if (!hasRecords) {
            _addLabelRow(p3, l3, "  (no landing records)");
        }
        l3.addStretch();

        # 4. Misc tab (aircraft_flown, taxi_distance, crash, crash_in_air)
        var (p4, l4) = _createScrollTab(m.tabs, "misc", "Misc", scrollW, scrollH);

        _addSectionHeader(p4, l4, "Aircraft Flown");
        var flownKeys = _sortedKeys(aircraft_flown);
        if (size(flownKeys) == 0) {
            _addLabelRow(p4, l4, "  (none)");
        } else {
            foreach (var ac; flownKeys) {
                var info = aircraft_flown[ac];
                var fullName = contains(info, "full_name") ? info.full_name : ac;
                var cnt = contains(info, "count") ? info.count : 0;
                var tagStr = (contains(info, "tags") and typeof(info.tags) == "vector" and size(info.tags) > 0)
                    ? string.join(", ", info.tags) : "none";
                var firstTs = contains(info, "first") and info.first != nil ? _formatTimestamp(num(info.first)) : "-";
                var lastTs = contains(info, "last") and info.last != nil ? _formatTimestamp(num(info.last)) : "-";
                _addLabelRow(p4, l4, sprintf("  %s (%s) - Launches: %d", fullName, ac, cnt));
                _addLabelRow(p4, l4, sprintf("    Tags: %s", tagStr));
                _addLabelRow(p4, l4, sprintf("    First: %s | Last: %s", firstTs, lastTs));
            }
        }

        _addSectionHeader(p4, l4, "Taxi Distance");
        var tDist = contains(s, "taxi_distance") and typeof(s.taxi_distance) == "hash"
            ? s.taxi_distance : {};
        var tDistKeys = _sortedKeys(tDist);
        if (size(tDistKeys) == 0) {
            _addLabelRow(p4, l4, "  (none)");
        } else {
            foreach (var ac; tDistKeys) {
                _addLabelRow(p4, l4, "  " ~ ac ~ ": " ~ _formatDistance(tDist[ac]));
            }
        }

        _populateCountSection(s, p4, l4, "crash", "Crashes");
        _populateCountSection(s, p4, l4, "crash_in_air", "Crashes in Air");
        l4.addStretch();

        # Bottom Close button
        var btnRow = canvas.HBoxLayout.new();
        btnRow.addStretch();
        var closeBtn = canvas.gui.widgets.Button.new(m.root, canvas.style, {})
            .setText("Close")
            .setFixedSize(96, 28)
            .listen("clicked", func { m.del(); });
        btnRow.addItem(closeBtn);
        m.vbox.addItem(btnRow);

        var hint = m.vbox.sizeHint();
        m.window.setSize([math.max(width, hint[0]), math.max(height, hint[1])]);

        return m;
    },

    del: func() {
        me.window.del();
    },
};

var showAchievements = func() {
    if (_achDialog != nil) {
        _achDialog.window.raise();
        return;
    }
    _achDialog = AchievementsDialog.new();
};

var showStats = func() {
    if (_statsDialog != nil) {
        _statsDialog.window.raise();
        return;
    }
    _statsDialog = StatsDialog.new();
};

var closeAll = func() {
    if (_achDialog != nil) {
        _achDialog.del();
        _achDialog = nil;
    }
    if (_statsDialog != nil) {
        _statsDialog.del();
        _statsDialog = nil;
    }
}; 
