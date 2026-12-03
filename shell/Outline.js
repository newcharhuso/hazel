.pragma library

// The shape of an open menu: the card (from x0, between top and bottom) running into the panel (from edge
// to x1, between ptop and pbottom) through curved joints of at most `fillet`. At either end the panel may
// reach past the card, be flush with it (the outline runs straight through) or stop short of it, as a menu
// grown from one icon of a tall card does. With no panel yet it is just the rounded card.
function path(x0, edge, x1, top, bottom, ptop, pbottom, fillet, round) {
    const rc = Math.min(round, (bottom - top) / 2);
    const d = [];
    const add = (...a) => d.push(a.join(" "));
    const arc = (r, sweep, x, y) => add("A", r, r, 0, 0, sweep, x, y);
    const l = x0 + 0.5, t = top + 0.5, b = bottom - 0.5;
    if (x1 - edge < 1) {
        add("M", l, t + rc);
        arc(rc, 1, l + rc, t);
        add("L", edge - 0.5 - rc, t);
        arc(rc, 1, edge - 0.5, t + rc);
        add("L", edge - 0.5, b - rc);
        arc(rc, 1, edge - 0.5 - rc, b);
        add("L", l + rc, b);
        arc(rc, 1, l, b - rc);
        add("Z");
        return d.join(" ");
    }
    const flushTop = Math.abs(top - ptop) < 1, flushBottom = Math.abs(pbottom - bottom) < 1;
    const insetTop = !flushTop && ptop > top, insetBottom = !flushBottom && pbottom < bottom;
    const rp = Math.max(0, Math.min(round + 4, (pbottom - ptop) / 2, (x1 - edge) / 2));
    // A joint grows with the panel and never needs more room than the one side leaves beyond the other.
    const room = (gap, corner) => Math.max(0, Math.min(fillet, gap - corner, x1 - edge - rp));
    const ct = insetTop ? Math.min(rc, (ptop - top) / 2) : rp;
    const cb = insetBottom ? Math.min(rc, (bottom - pbottom) / 2) : rp;
    const u = flushTop ? 0 : room(Math.abs(top - ptop), ct);
    const w = flushBottom ? 0 : room(Math.abs(pbottom - bottom), cb);
    const r = x1 - 0.5, t2 = ptop + 0.5, b2 = pbottom - 0.5, e = edge + 0.5;
    add("M", l, t + rc);
    arc(rc, 1, l + rc, t);
    if (flushTop) {
        add("L", r - rp, t);
        arc(rp, 1, r, t + rp);
    } else if (insetTop) {
        add("L", e - ct, t);
        arc(ct, 1, e, t + ct);
        add("L", e, t2 - u);
        if (u > 0.5) arc(u, 0, e + u, t2);
        add("L", r - rp, t2);
        arc(rp, 1, r, t2 + rp);
    } else {
        add("L", e - u, t);
        if (u > 0.5) arc(u, 0, e, t - u);
        add("L", e, t2 + rp);
        arc(rp, 1, e + rp, t2);
        add("L", r - rp, t2);
        arc(rp, 1, r, t2 + rp);
    }
    if (flushBottom) {
        add("L", r, b - rp);
        arc(rp, 1, r - rp, b);
    } else if (insetBottom) {
        add("L", r, b2 - rp);
        arc(rp, 1, r - rp, b2);
        add("L", e + w, b2);
        if (w > 0.5) arc(w, 0, e, b2 + w);
        add("L", e, b - cb);
        arc(cb, 1, e - cb, b);
    } else {
        add("L", r, b2 - rp);
        arc(rp, 1, r - rp, b2);
        add("L", e + rp, b2);
        arc(rp, 1, e, b2 - rp);
        add("L", e, b + w);
        if (w > 0.5) arc(w, 0, e - w, b);
    }
    add("L", l + rc, b);
    arc(rc, 1, l, b - rc);
    add("Z");
    return d.join(" ");
}
