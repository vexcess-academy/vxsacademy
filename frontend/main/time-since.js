const UNITS = [
    ["year", 31536000],
    ["month", 2592000],
    ["day", 86400],
    ["hour", 3600],
    ["minute", 60],
    ["second", 1],
];

/** Relative time from `date` until now, e.g. "3 minutes". */
export function timeSince(date) {
    const then = date instanceof Date ? date.getTime() : new Date(date).getTime();
    let seconds = Math.floor((Date.now() - then) / 1000);
    if (!Number.isFinite(seconds)) {
        return "unknown";
    }
    if (seconds < 0) {
        seconds = 0;
    }

    for (const [name, size] of UNITS) {
        const interval = Math.floor(seconds / size);
        if (interval >= 1 || name === "second") {
            return interval + " " + name + (interval === 1 ? "" : "s");
        }
    }
}
