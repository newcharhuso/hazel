.pragma library

// The shape of an open menu: the card (from x0, between top and bottom) running into the panel (from edge
// to x1, between ptop and pbottom) through curved joints of at most `fillet`. Where the panel is flush with
// the card, the outline runs straight through. With no panel yet it is just the rounded card.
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
    const flushTop = top - ptop < 1, flushBottom = pbottom - bottom < 1;
    const rp = Math.max(0, Math.min(round + 4, (pbottom - ptop) / 2, (x1 - edge) / 2));
    // A joint grows with the panel and never needs more room than there is above or below the card.
    const u = flushTop ? 0 : Math.max(0, Math.min(fillet, top - ptop - rp, x1 - edge));
    const w = flushBottom ? 0 : Math.max(0, Math.min(fillet, pbottom - bottom - rp, x1 - edge));
    const r = x1 - 0.5, t2 = ptop + 0.5, b2 = pbottom - 0.5, e = edge + 0.5;
    add("M", l, t + rc);
    arc(rc, 1, l + rc, t);
    if (flushTop) {
        add("L", r - rp, t);
        arc(rp, 1, r, t + rp);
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
