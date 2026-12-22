.pragma library
// Typo tolerance for NexusOS Spotlight: the "typo" tier of DankMaterialShell's search matcher.
// Ported from AvengeMedia/DankMaterialShell quickshell/Common/SearchMatch.js (commit 283fad48):
// boundedLevenshtein, exceedsEdits, typoCandidateScore and typoScore are copied unchanged; the
// prepared item/query objects are replaced by plain lower-case strings, and the result is a
// quality in 0..1 (DMS multiplies it by Tier.typo). Used below every exact / prefix / substring /
// subsequence match, so it only rescues queries that would otherwise find nothing ("nautlius").
//
// MIT License
// Copyright (c) 2025 Avenge Media LLC
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions: The above copyright notice and this
// permission notice shall be included in all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT
// OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

const minQuality = 0.6;

function tokenize(text) {
    return text.toLowerCase().trim().split(/[\s\-_]+/).filter(w => w.length > 0);
}

// Distances above limit are reported as limit + 1; row minimums never decrease.
function boundedLevenshtein(s1, s2, limit, prev, curr) {
    for (let j = 0; j <= s2.length; j++)
        prev[j] = j;
    for (let i = 1; i <= s1.length; i++) {
        curr[0] = i;
        let rowMin = i;
        for (let j = 1; j <= s2.length; j++) {
            const cost = s1[i - 1] === s2[j - 1] ? 0 : 1;
            curr[j] = Math.min(prev[j] + 1, curr[j - 1] + 1, prev[j - 1] + cost);
            rowMin = Math.min(rowMin, curr[j]);
        }
        if (rowMin > limit)
            return limit + 1;
        [prev, curr] = [curr, prev];
    }
    return prev[s2.length];
}

// Characters absent from the other string each cost at least one edit.
function exceedsEdits(candidate, q, maxEdits) {
    let missing = 0;
    for (let i = 0; i < candidate.length; i++) {
        if (q.indexOf(candidate[i]) < 0 && ++missing > maxEdits)
            return true;
    }
    missing = 0;
    for (let i = 0; i < q.length; i++) {
        if (candidate.indexOf(q[i]) < 0 && ++missing > maxEdits)
            return true;
    }
    return false;
}

function typoCandidateScore(candidate, q, prev, curr) {
    const len = Math.max(candidate.length, q.length);
    const maxEdits = Math.floor(len * (1 - minQuality) + 1e-9);
    if (Math.abs(candidate.length - q.length) > maxEdits || exceedsEdits(candidate, q, maxEdits))
        return 0;
    const edits = boundedLevenshtein(candidate, q, maxEdits, prev, curr);
    return edits > maxEdits ? 0 : 1 - edits / len;
}

// text, q: lower-case strings. Returns 0 (no match) or a quality in [minQuality, 1].
// minLen: shortest query that may match with typos (DMS: 3; Spotlight uses 4).
function typoQuality(text, q, minLen) {
    if (q.length < (minLen ?? 3) || /\s/.test(q.trim()))
        return 0;
    const prev = new Array(q.length + 1);
    const curr = new Array(q.length + 1);
    const words = tokenize(text);
    let best = typoCandidateScore(text, q, prev, curr);
    for (let i = 0; i < words.length; i++)
        best = Math.max(best, typoCandidateScore(words[i], q, prev, curr));
    if (q.length >= 4) {
        for (let i = 0; i < words.length; i++) {
            if (words[i].length > q.length)
                best = Math.max(best, typoCandidateScore(words[i].slice(0, q.length), q, prev, curr));
        }
    }
    return best;
}
