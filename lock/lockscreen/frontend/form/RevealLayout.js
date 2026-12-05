// Each entry is [column offset, row offset, movement wave],
// relative to the cell's final position.
var MOVES = [
    [0, 0, 1], [0, -1, 0], [0, -1, 1], [-1, 0, 0], [0, 0, 1],
    [0, -1, 1], [-1, 0, 0], [0, -1, 0], [0, 1, 1], [-1, 0, 0],
    [0, -1, 0], [-1, 0, 0], [0, 1, 1], [-1, 0, 0], [0, 1, 1],
    [-1, 0, 0], [0, 1, 0], [0, 0, 1], [0, 1, 1], [-1, 0, 0], [0, 0, 1]
];
function count(length) { return Math.max(0, Math.min(21, Math.floor(length))); }
function layout(length) {
    const n = count(length);
    // Include Enter when centering the second row beneath the first.
    const top = Math.min(n, 11);
    const bottom = Math.max(0, n - top);
    const columns = top + 1;
    const result = [];
    for (let i = 0; i < n; ++i) {
        const x = i < top ? i : (columns - bottom) / 2 + i - top;
        result.push({ x: x * 80, y: i < top ? 0 : 80,
                      dx: MOVES[i][0] * 80, dy: MOVES[i][1] * 80,
                      wave: MOVES[i][2] });
    }
    return { cells: result, width: columns * 80, height: bottom ? 160 : 80,
             submitX: top * 80, submitY: 0 };
}
function progress(elapsedMs, delayMs, durationMs) {
    return Math.max(0, Math.min(1, (elapsedMs - delayMs) / durationMs));
}
function ease(value) { return 1 - Math.pow(1 - value, 3); }
// All blocks appear at their starting positions before either movement wave.
var SLIDE_DURATION_MS = 134;
var REVEAL_DURATION_MS = 180 + 2 * SLIDE_DURATION_MS;
function revealFade(elapsedMs, rank) { return ease(progress(elapsedMs, rank * 4, 90)); }
function revealMovement(elapsedMs, wave) { return ease(progress(elapsedMs, 180 + wave * SLIDE_DURATION_MS, SLIDE_DURATION_MS)); }
function ranks(size) {
    const values = [];
    for (let i = 0; i < size; ++i) values.push(i);
    for (let j = size - 1; j > 0; --j) {
        const k = Math.floor(Math.random() * (j + 1));
        const swap = values[j];
        values[j] = values[k];
        values[k] = swap;
    }
    return values;
}
