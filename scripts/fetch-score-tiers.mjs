#!/usr/bin/env node
// Writes Data/ScoreTiers.lua from Raider.IO's score colours, lowest score first,
// in the format the leaderboard server writes (addon data contract, section 4).
// The server refreshes the file every day; this script fills it by hand.
//
//   node scripts/fetch-score-tiers.mjs [season]        (default season-mn-2)
//   node scripts/fetch-score-tiers.mjs season-mn-2 tiers.json   (from a saved answer)

import { readFile, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const season = process.argv[2] || 'season-mn-2';
const saved = process.argv[3];
const root = join(dirname(fileURLToPath(import.meta.url)), '..');

let json;
if (saved) {
	json = JSON.parse(await readFile(saved, 'utf8'));
} else {
	const url = `https://raider.io/api/v1/mythic-plus/score-tiers?season=${encodeURIComponent(season)}`;
	const response = await fetch(url, { headers: { accept: 'application/json' } });
	if (!response.ok) throw new Error(`Raider.IO answered ${response.status}`);
	json = await response.json();
}

// The same rules as the site's parseScoreTiers: a number and a 6-digit colour, first one per score.
const HEX = /^#?([0-9a-f]{6})$/i;
const colors = new Map();
for (const tier of Array.isArray(json) ? json : []) {
	const hex = typeof tier?.rgbHex === 'string' ? HEX.exec(tier.rgbHex) : null;
	if (typeof tier?.score !== 'number' || !Number.isFinite(tier.score) || !hex) continue;
	if (!colors.has(tier.score)) colors.set(tier.score, hex[1].toLowerCase());
}
if (colors.size < 2) throw new Error('Raider.IO gave fewer than two usable tiers');
const tiers = [...colors].sort((a, b) => a[0] - b[0]);

const generatedAt = Math.floor(Date.now() / 1000);
const lines = [
	'-- Generated: Raider.IO Mythic+ score colours, lowest score first. Do not edit by hand;',
	'-- the leaderboard server rewrites this file (scripts/fetch-score-tiers.mjs does it by hand).',
	'local GG = MrMythicalGradientGrinder or {}',
	'MrMythicalGradientGrinder = GG',
	'GG.ScoreTiers = {',
	`    generatedAt = ${generatedAt},`,
	`    season = ${JSON.stringify(season)},`,
	'    tiers = {',
	...tiers.map(([score, color]) => `        { score = ${score}, color = "${color}" },`),
	'    },',
	'}',
	''
];
await writeFile(join(root, 'Data', 'ScoreTiers.lua'), lines.join('\n'));
console.log(`Data/ScoreTiers.lua: ${tiers.length} tiers, ${tiers[0][0]} to ${tiers[tiers.length - 1][0]}`);
