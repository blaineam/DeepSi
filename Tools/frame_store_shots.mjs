#!/usr/bin/env node
// Frames the App Store screenshots: one design per device, one caption and background per slide and language.
//
//   MONKR_DIR=~/src/Monkr node Tools/frame_store_shots.mjs [--device iphone-6.9] [--locale de-DE]
//
// Reads   screenshots/<device>/[<locale>/]NN-name.png      (Tools/capture_screenshots.sh)
//         docs/appstore-screenshots/store-*.monkr + captions.json
// Writes  screenshots/<device>/[<locale>/]framed/NN-name.png
//
// The shared pipeline frames a whole set with one design, so it cannot caption slides one by one. Upload the framed
// folders with screenshots/asc-screenshots.mjs of the shared toolkit (docs/looks-and-packs.md has the command).
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const option = (name) => { const i = process.argv.indexOf(name); return i > 0 ? process.argv[i + 1] : undefined; };
const monkr = process.env.MONKR_DIR && join(process.env.MONKR_DIR, 'bin/monkr.mjs');
if (!monkr || !existsSync(monkr)) { console.error('Set MONKR_DIR to a Monkr checkout.'); process.exit(2); }

const devices = { 'iphone-6.9': 'store-iphone.monkr', 'ipad-13': 'store-ipad.monkr' };
const { slides } = JSON.parse(readFileSync(join(root, 'docs/appstore-screenshots/captions.json'), 'utf8'));
const work = mkdtempSync(join(tmpdir(), 'deepsi-frames-'));
let missing = 0, made = 0;

for (const [device, design] of Object.entries(devices)) {
	if (option('--device') && option('--device') !== device) continue;
	const base = JSON.parse(readFileSync(join(root, 'docs/appstore-screenshots', design), 'utf8'));
	for (const locale of Object.keys(slides[0].headline)) {
		if (option('--locale') && option('--locale') !== locale) continue;
		const folder = join(root, 'screenshots', device, locale === 'en-US' ? '' : locale);
		for (const slide of slides) {
			const raw = join(folder, `${slide.file}.png`);
			if (!existsSync(raw)) { console.error(`missing ${raw}`); missing++; continue; }
			const project = structuredClone(base);
			project.background.gradientCss = slide.background;
			for (const block of project.textBlocks) block.text = slide[block.id][locale];
			const file = join(work, 'slide.monkr');
			writeFileSync(file, JSON.stringify(project));
			execFileSync('node', [monkr, 'render', file, '--out', work, '--screenshots', raw], { stdio: ['ignore', 'ignore', 'inherit'] });
			mkdirSync(join(folder, 'framed'), { recursive: true });
			renameSync(join(work, `${slide.file}.png`), join(folder, 'framed', `${slide.file}.png`));
			made++;
		}
	}
}
console.log(`${made} framed, ${missing} missing`);
process.exit(missing ? 1 : 0);
