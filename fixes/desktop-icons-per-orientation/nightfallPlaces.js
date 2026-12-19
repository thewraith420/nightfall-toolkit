// Added by nightfall-toolkit (desktop-icons-per-orientation).
// One saved position per screen layout ("1366x768"), kept beside DING's
// single nautilus-icon-position, which stays the last position written.

function layoutKey(desktops) {
    if (!desktops || !desktops.length)
        return '';
    const span = (pos, size) => Math.max(...desktops.map(d => d[pos] + d[size])) -
        Math.min(...desktops.map(d => d[pos]));
    return `${span('x', 'width')}x${span('y', 'height')}`;
}

function parse(text) {
    const places = {};
    for (const entry of (text || '').split(';')) {
        const m = entry.match(/^(\d+x\d+):(-?\d+),(-?\d+)$/);
        if (m)
            places[m[1]] = [Number(m[2]), Number(m[3])];
    }
    return places;
}

function format(places) {
    return Object.entries(places).map(([k, p]) => `${k}:${p[0]},${p[1]}`).join(';');
}

// DING empties the single position itself (drops, moves, renames), so without
// one the per-layout entries are stale and must not be used.
function get(single, places, key) {
    if (!single)
        return null;
    return places[key] || single;
}

function put(single, places, key, pos) {
    if (!pos)
        return {single: null, places: {}};
    const map = single ? Object.assign({}, places) : {};
    if (key) {
        // A position from before this change, or from the other layout, is
        // about to be overwritten: keep it for the rotated screen.
        const [w, h] = key.split('x').map(Number);
        const rotated = `${h}x${w}`;
        if (single && rotated !== key && !map[rotated] && single[0] < h && single[1] < w)
            map[rotated] = [single[0], single[1]];
        map[key] = [Math.round(pos[0]), Math.round(pos[1])];
    }
    return {single: [pos[0], pos[1]], places: map};
}
