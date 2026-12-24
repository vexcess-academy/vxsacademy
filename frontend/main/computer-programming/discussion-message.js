const RESERVED_PROGRAM_SEGMENTS = new Set([
    "browse", "ka-browse", "javascript", "webgl", "new",
]);
const TRAILING_PUNCT = /[.,;:!?)}\]'"]+$/;
const HTTPS_URL_REGEX = /https:\/\/[^\s<>"']+/gi;
const MAX_EMBEDS = 2;

function trimTrailingPunctuation(url) {
    let trimmed = url.replace(TRAILING_PUNCT, "");
    const open = (trimmed.match(/\(/g) || []).length;
    let close = (trimmed.match(/\)/g) || []).length;
    while (close > open && trimmed.endsWith(")")) {
        trimmed = trimmed.slice(0, -1);
        close--;
    }
    return trimmed;
}

function parseHttpsUrl(raw) {
    const href = trimTrailingPunctuation(raw);
    try {
        const url = new URL(href);
        return url.protocol === "https:" ? url : null;
    } catch {
        return null;
    }
}

function isAllowedVxsHost(host) {
    const h = host.toLowerCase();
    if (h === "vxsacademy.org" || h === "www.vxsacademy.org") return true;
    if (h === "127.0.0.1" || h === "localhost" || h === "::1") return true;
    return h === window.location.hostname.toLowerCase();
}

function programIdFromUrl(url) {
    if (!isAllowedVxsHost(url.hostname)) return null;
    const match = /^\/computer-programming\/([^/?#]+)/i.exec(url.pathname);
    if (!match || RESERVED_PROGRAM_SEGMENTS.has(match[1].toLowerCase())) return null;
    return match[1];
}

export function splitMessageContent(text) {
    if (!text) return [{ kind: "text", value: text ?? "" }];

    const segments = [];
    const re = new RegExp(HTTPS_URL_REGEX.source, HTTPS_URL_REGEX.flags);
    let lastIndex = 0;

    for (const match of text.matchAll(re)) {
        const raw = match[0];
        const start = match.index ?? 0;
        if (start > lastIndex) {
            segments.push({ kind: "text", value: text.slice(lastIndex, start) });
        }
        const url = parseHttpsUrl(raw);
        if (url) {
            const display = trimTrailingPunctuation(raw);
            segments.push({ kind: "link", href: display, display });
            lastIndex = start + display.length;
        } else {
            segments.push({ kind: "text", value: raw });
            lastIndex = start + raw.length;
        }
    }

    if (lastIndex < text.length) {
        segments.push({ kind: "text", value: text.slice(lastIndex) });
    }
    return segments.length ? segments : [{ kind: "text", value: text }];
}

export function extractProgramLinks(text) {
    if (!text) return [];
    const seen = new Set();
    const ids = [];
    const re = new RegExp(HTTPS_URL_REGEX.source, HTTPS_URL_REGEX.flags);

    for (const match of text.matchAll(re)) {
        const url = parseHttpsUrl(match[0]);
        const id = url && programIdFromUrl(url);
        if (id && !seen.has(id)) {
            seen.add(id);
            ids.push(id);
            if (ids.length === MAX_EMBEDS) break;
        }
    }
    return ids;
}

const programCardCache = new Map();

export async function fetchProgramCards(ids) {
    const missing = ids.filter((id) => !programCardCache.has(id)).slice(0, MAX_EMBEDS);
    if (missing.length > 0) {
        try {
            const response = await fetch(
                `/API/programCards?ids=${encodeURIComponent(missing.join(","))}`
            );
            if (response.ok) {
                const list = await response.json();
                if (Array.isArray(list)) {
                    for (const card of list) {
                        if (card?.id) programCardCache.set(card.id, card);
                    }
                }
            }
        } catch {}
        for (const id of missing) {
            if (!programCardCache.has(id)) programCardCache.set(id, null);
        }
    }

    const out = new Map();
    for (const id of ids) {
        const card = programCardCache.get(id);
        if (card) out.set(id, card);
    }
    return out;
}

export function isExternalLink(href) {
    try {
        return new URL(href).origin !== window.location.origin;
    } catch {
        return true;
    }
}
