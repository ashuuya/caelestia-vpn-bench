// SPDX-License-Identifier: GPL-3.0-or-later
//
// Pure gauge math shared by the live benchmark visualisation.

.pragma library

var SPEED_LADDER = [100, 250, 500, 800, 1000, 1600, 2000, 2500];
var RISE_AT = 0.92;
var MIN_STEP_INTERVAL = 0.30;

function clamp(value, low, high) {
    return Math.min(Math.max(value, low), high);
}

function valid(value) {
    return typeof value === "number" && isFinite(value) && value >= 0;
}

function pickStep(value, currentCap, now, lastChange, ladder) {
    var cap = ladder.indexOf(currentCap) >= 0 ? currentCap : ladder[0];
    if (!valid(value) || now < lastChange + MIN_STEP_INTERVAL - 0.000001)
        return { cap: cap, at: lastChange };
    if (value <= cap * RISE_AT)
        return { cap: cap, at: lastChange };
    var idx = ladder.indexOf(cap);
    if (idx + 1 < ladder.length)
        return { cap: ladder[idx + 1], at: now };
    return { cap: cap, at: lastChange };
}

function thresholds(basePing, baseJitter) {
    var bp = valid(basePing) && basePing > 0 ? basePing : 120;
    var bj = valid(baseJitter) && baseJitter > 0 ? baseJitter : 3;
    return {
        ping: [clamp(bp * 1.15, 60, 120), clamp(bp * 1.5, 150, 250), 250],
        jitter: [clamp(bj * 2, 5, 10), clamp(bj * 3.5, 15, 30), 30]
    };
}

function speedFactor(speedMbps) {
    if (!valid(speedMbps) || speedMbps <= 0)
        return -1;
    return clamp(Math.log(1 + speedMbps) / Math.LN10 / (Math.log(701) / Math.LN10), 0, 1);
}

function speedAmplitude(speedMbps) {
    const f = speedFactor(speedMbps);
    if (f < 0)
        return 0;
    return (0.10 + 0.40 * f) * clamp(speedMbps / 0.5, 0, 1);
}

function speedFrequency(speedMbps) {
    const f = speedFactor(speedMbps);
    return f < 0 ? 6 : 6 + 6 * f;
}

function qualityFraction(index) {
    if (index < 0)
        return 0;
    return clamp(1 - index * 0.25, 0.25, 1);
}

function qualIndex(value, limits) {
    if (!valid(value))
        return -1;
    if (value <= limits[0])
        return 0;
    if (value <= limits[1])
        return 1;
    if (value <= limits[2])
        return 2;
    return 3;
}

function mixColor(a, b, k) {
    var t = clamp(k, 0, 1);
    return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t, a.length > 3 ? a[3] : 1];
}

// palette: [accent, success, warning, error] as [r, g, b] in 0..1.
function qualityColor(value, limits, palette) {
    var accent = palette[0];
    var success = palette[1];
    var warning = palette[2];
    var error = palette[3];
    if (!valid(value) || limits.length < 3)
        return [accent[0], accent[1], accent[2], 1];
    if (value <= limits[0] * 0.45)
        return mixColor(accent, success, value / Math.max(0.0001, limits[0] * 0.45));
    if (value <= limits[0])
        return [success[0], success[1], success[2], 1];
    if (value <= limits[1])
        return mixColor(success, warning,
                        (value - limits[0]) / Math.max(0.0001, limits[1] - limits[0]));
    if (value <= limits[2])
        return mixColor(warning, error,
                        (value - limits[1]) / Math.max(0.0001, limits[2] - limits[1]));
    return [error[0], error[1], error[2], 1];
}

function formatNumber(value, digits) {
    if (!valid(value))
        return "\u2014";
    return Number(value).toFixed(digits);
}

function liveJitter(samples) {
    if (!samples || samples.length < 2)
        return NaN;
    var start = Math.max(1, samples.length - 10);
    var sum = 0;
    var count = 0;
    for (var i = start; i < samples.length; ++i) {
        var a = samples[i - 1];
        var b = samples[i];
        if (valid(a) && valid(b)) {
            sum += Math.abs(b - a);
            ++count;
        }
    }
    return count > 0 ? sum / count : NaN;
}
