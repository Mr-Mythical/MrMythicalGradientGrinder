// Writes tests/fixtures/gradient-parity.lua: the site's own Gradient Grinder
// results (src/lib/calculations/gradient.ts and gradientView.ts, run as they
// are) for the tiers in Data/ScoreTiers.lua and many lists of scores.
// tests/gradient_test.lua checks the Lua port against it.
//
// Run with the SvelteKit repo's own tsx, from anywhere; nothing is written
// into the SvelteKit repo:
//
//   node <SvelteKit>/node_modules/tsx/dist/cli.mjs scripts/gradient-parity.mts <SvelteKit>
//
// e.g. node ../../SvelteKit/node_modules/tsx/dist/cli.mjs scripts/gradient-parity.mts ../../SvelteKit

import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const siteRoot = resolve(process.argv[2] ?? '../../SvelteKit');
const addonRoot = join(dirname(fileURLToPath(import.meta.url)), '..');
const calc = (file: string) => pathToFileURL(join(siteRoot, 'src', 'lib', 'calculations', file)).href;

const G = await import(calc('gradient.ts'));
const V = await import(calc('gradientView.ts'));
const C = await import(calc('scoreColor.ts'));

type Tier = readonly [number, string];

// --- Tiers: the shipped real ones, through the site's own parser.
const luaTiers = await readFile(join(addonRoot, 'Data', 'ScoreTiers.lua'), 'utf8');
const raw = [...luaTiers.matchAll(/score\s*=\s*([\d.]+)\s*,\s*color\s*=\s*"([0-9a-fA-F]{6})"/g)].map(
	(m) => ({ score: Number(m[1]), rgbHex: `#${m[2]}` })
);
const real: Tier[] = C.parseScoreTiers(raw);
if (!real || real.length < 2) throw new Error('Data/ScoreTiers.lua holds no tiers');

const tierSets: Record<string, Tier[]> = {
	real,
	two: [
		[4350, 'ff8000'],
		[0, 'ffffff']
	],
	// Repeated colours: steps of no length on the bar.
	flat: [
		[400, '0000ff'],
		[300, '00ff00'],
		[200, '00ff00'],
		[100, 'ffffff'],
		[0, 'ffffff']
	],
	three: [
		[3000, 'a335ee'],
		[1500, '0070dd'],
		[500, '1eff00']
	]
};
const noBarSets: Record<string, Tier[]> = {
	single: [[100, 'ffffff']],
	sameColor: [
		[0, 'abcdef'],
		[100, 'abcdef'],
		[200, 'abcdef']
	],
	empty: []
};

// --- Scores. A seeded random source so the fixture is the same every run.
let seed = 0x2545f491;
const random = () => {
	seed ^= seed << 13;
	seed ^= seed >>> 17;
	seed ^= seed << 5;
	return (seed >>> 0) / 4294967296;
};

type Score = number | null | undefined;

function scoreLists(top: number, bar: any): Record<string, Score[]> {
	const lists: Record<string, Score[]> = {
		empty: [],
		one: [3000],
		oneLow: [250],
		nil: [null],
		zero: [0],
		negative: [-5],
		notANumber: [NaN],
		infinite: [Infinity, 2500],
		minusInfinite: [-Infinity, 2500],
		duplicates: [2500, 2500, 2500],
		duplicatesMixed: [3100, 2800, 3100, 2800, 2800],
		belowScale: [50, 10, 1, 199.9],
		atBottom: [bar.scores[0], bar.scores[0]],
		aboveScale: [5000, 4800, top, top - 0.5],
		atTop: [top],
		fractions: [2999.6, 2876.25, 1999.5, 3333.333],
		withNils: [3100, null, 2800, undefined, 0, 2900.5],
		fifteen: [3400, 3250, 3100, 3000, 2900, 2800, 2650, 2500, 2400, 2250, 2000, 1800, 1500, 1200, 800],
		twenty: Array.from({ length: 20 }, (_, i) => 3300 - i * 37),
		sameTwenty: Array.from({ length: 20 }, () => 2700),
		ladderTops: G.ladder(bar).map((step: any) => step.toScore),
		ladderTopsPlus: [...G.ladder(bar).map((step: any) => step.toScore), 3000, 2000],
		pushBelowTop: [top - 10, top - 100, top - 399, top - 401],
		pushEdges: [20, 40, 60, 3980, 4000, 4020],
		example: [3250, 2900, 2880, 2400, 1900]
	};
	for (let k = 0; k < 60; k++) {
		const length = Math.floor(random() * 22);
		const list: Score[] = [];
		for (let i = 0; i < length; i++) {
			const r = random();
			if (r < 0.06) list.push(null);
			else if (r < 0.1) list.push(0);
			else if (r < 0.5) list.push(Math.round(random() * (top + 300)));
			else list.push(Math.round((1500 + random() * (top - 1300)) * 10) / 10);
		}
		lists[`random${k + 1}`] = list;
	}
	return lists;
}

function caseFor(bar: any, scores: Score[]) {
	const lit = G.stretches(bar, scores);
	// What 100 more score adds, per character with a score (as the page's "next").
	const gainAt = scores.map((score, i) =>
		typeof score === 'number' && Number.isFinite(score) && score > 0
			? G.gainAt(bar, scores, i, score + 100)
			: null
	);
	const parts = G.litParts(lit);
	return {
		scores,
		score: G.gradientScore(bar, scores),
		points: V.points(G.gradientScore(bar, scores)),
		stretches: lit,
		parts,
		unlit: V.unlitParts(parts),
		push: G.bestPush(bar, scores),
		gainFromNew: [2000, 2500, 3000].map((s) => G.gainFromNew(bar, scores, s)),
		gainAt
	};
}

function barCase(tiers: Tier[]) {
	const bar = G.gradientBar(tiers)!;
	const top = bar.scores[bar.scores.length - 1];
	const bottom = bar.scores[0];
	const placeOf: [number, number][] = [];
	const probe = new Set<number>([-100, 0, 0.5, top + 1, top + 1000]);
	for (let s = bottom - 50; s <= top + 50; s += 13) probe.add(s);
	for (const s of bar.scores) {
		probe.add(s);
		probe.add(s - 0.5);
		probe.add(s + 0.5);
	}
	for (const s of [...probe].sort((a, b) => a - b)) placeOf.push([s, G.placeOf(bar, s)]);

	const places = new Set<number>([-0.1, 0, 1, 1.1, 1e-12, 1 - 1e-12]);
	for (let i = 0; i <= 997; i++) places.add(i / 997);
	for (const p of bar.places) places.add(p);
	const at = [...places].sort((a, b) => a - b).map((p) => ({
		place: p,
		score: G.scoreAtPlace(bar, p),
		color: G.colorAtPlace(bar, p),
		rgb: G.rgbAtPlace(bar, p)
	}));

	const worth: [number, number, number][] = [];
	for (let i = 0; i < 50; i++) {
		const a = random();
		const b = a + random() * (1 - a);
		worth.push([a, b, G.worthBetween(a, b)]);
	}
	worth.push([0, 1, G.worthBetween(0, 1)], [0, 0, G.worthBetween(0, 0)]);

	const lists = scoreLists(top, bar);
	const cases: Record<string, unknown> = {};
	for (const [name, scores] of Object.entries(lists)) cases[name] = caseFor(bar, scores);

	return {
		tiers: [...tiers].sort((a, b) => a[0] - b[0]).map(([score, color]) => ({ score, color })),
		bar,
		placeOf,
		at,
		worth,
		ladder: G.ladder(bar),
		axis: V.axisMarks(bar),
		cases
	};
}

const fixture = {
	constants: {
		FULL_BAR_CHARACTERS: G.FULL_BAR_CHARACTERS,
		TOP_WORTH: G.TOP_WORTH,
		STRETCH: G.STRETCH,
		LEFTOVER: G.LEFTOVER
	},
	points: [0, 0.0664, 0.06649, 0.0665, 0.12345, 0.5, 0.99951, 1, 0.00049].map((s) => [
		s,
		V.points(s),
		V.gainPoints(s)
	]),
	oklab: ['ffffff', '000000', 'ff8000', '1eff00', 'a335ee', '0070dd', '7f7f7f'].map((c) => [
		c,
		C.oklabOf(c)
	]),
	bars: Object.fromEntries(Object.entries(tierSets).map(([name, tiers]) => [name, barCase(tiers)])),
	noBars: Object.fromEntries(
		Object.entries(noBarSets).map(([name, tiers]) => [
			name,
			{
				tiers: [...tiers].sort((a, b) => a[0] - b[0]).map(([score, color]) => ({ score, color })),
				isNull: G.gradientBar(tiers) === null
			}
		])
	)
};

// --- As a Lua table.
const IDENT = /^[A-Za-z_][A-Za-z0-9_]*$/;
const KEYWORDS = new Set(
	'and break do else elseif end false for function goto if in local nil not or repeat return then true until while'.split(' ')
);
function lua(value: unknown, indent = ''): string {
	if (value === null || value === undefined) return 'nil';
	if (typeof value === 'number') {
		if (Number.isNaN(value)) return '(0/0)';
		if (value === Infinity) return 'math.huge';
		if (value === -Infinity) return '-math.huge';
		return String(value);
	}
	if (typeof value === 'boolean') return String(value);
	if (typeof value === 'string') return JSON.stringify(value);
	const inner = indent + '\t';
	if (Array.isArray(value)) {
		if (value.length === 0) return '{ n = 0 }';
		const flat = value.every((v) => v === null || v === undefined || typeof v !== 'object');
		const items = value.map((v) => lua(v, inner));
		if (flat) return `{ ${items.join(', ')}, n = ${value.length} }`;
		return `{\n${items.map((i) => inner + i + ',').join('\n')}\n${inner}n = ${value.length},\n${indent}}`;
	}
	const entries = Object.entries(value as Record<string, unknown>).map(([k, v]) => {
		const key = IDENT.test(k) && !KEYWORDS.has(k) ? k : `[${JSON.stringify(k)}]`;
		return `${inner}${key} = ${lua(v, inner)},`;
	});
	return `{\n${entries.join('\n')}\n${indent}}`;
}

const out = [
	'-- Generated by scripts/gradient-parity.mts from the site\'s gradient.ts, gradientView.ts',
	'-- and scoreColor.ts. Do not edit by hand; run the script again instead.',
	'-- Arrays carry their length as n (they may hold nils); indexes in them are the',
	'-- site\'s, counted from 0.',
	`-- Tiers: Data/ScoreTiers.lua as of ${new Date().toISOString().slice(0, 10)} (${real.length} tiers).`,
	`return ${lua(fixture)}`,
	''
].join('\n');

await mkdir(join(addonRoot, 'tests', 'fixtures'), { recursive: true });
await writeFile(join(addonRoot, 'tests', 'fixtures', 'gradient-parity.lua'), out);
const caseCount = Object.values(fixture.bars).reduce(
	(n, b: any) => n + Object.keys(b.cases).length,
	0
);
console.log(
	`tests/fixtures/gradient-parity.lua: ${Object.keys(fixture.bars).length} bars, ${caseCount} score lists, ${(out.length / 1024).toFixed(0)} KiB`
);
