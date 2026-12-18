import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { expect, test } from '@playwright/test';
import pixelmatch from 'pixelmatch';
import { PNG } from 'pngjs';
import { serve } from './serve.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const build = join(here, '..', 'build', 'web-visual');
const goldens = join(here, 'goldens');
const results = join(here, 'results');
const update = process.env.UPDATE_GOLDENS === '1';

const scenes = {
  queue: { width: 390, height: 844 },
  polls: { width: 390, height: 844 },
  toasts: { width: 390, height: 844 },
  display: { width: 1280, height: 720 },
};
const skins = ['neo-gel', 'minimal'];
const events = ['none', 'christmas'];
const renderers = { chromium: 'skwasm', webkit: 'canvaskit' };

const maxDiffRatio = 0.001;
const stableTries = 8;
const knownIssues = {
  'webkit/polls-neo-gel-none':
    'neo-gel shaders misrender on CanvasKit and sometimes leave a stray blob',
};

let server;
test.beforeAll(async () => {
  if (!existsSync(join(build, 'index.html'))) {
    throw new Error(`no visual build at ${build}: run make client-visual`);
  }
  server = await serve(build);
});
test.afterAll(async () => server?.close());

function decode(buffer) {
  return PNG.sync.read(buffer);
}

function diff(a, b) {
  if (a.width !== b.width || a.height !== b.height) {
    return { pixels: Infinity, image: null };
  }
  const image = new PNG({ width: a.width, height: a.height });
  const pixels = pixelmatch(a.data, b.data, image.data, a.width, a.height, {
    threshold: 0.1,
  });
  return { pixels, image };
}

for (const [scene, viewport] of Object.entries(scenes)) {
  for (const skin of skins) {
    for (const event of events) {
      const name = `${scene}-${skin}-${event}`;
      test(name, async ({ page, browserName }) => {
        const known = knownIssues[`${browserName}/${name}`];
        test.fixme(known !== undefined, known);
        const blocked = [];
        const errors = [];
        page.on('pageerror', (e) => errors.push(String(e)));
        await page.route('**/*', (route) => {
          const url = route.request().url();
          if (url.startsWith(server.origin)) return route.continue();
          blocked.push(url);
          return route.abort();
        });
        await page.setViewportSize(viewport);
        const query = new URLSearchParams({ scene, skin, event, fx: 'lite' });
        await page.goto(`${server.origin}/?${query}`);
        await page.waitForFunction(
          () =>
            document.body.hasAttribute('data-visual-ready') ||
            document.body.hasAttribute('data-visual-error'),
          null,
          { timeout: 90_000 },
        );
        const failure = await page.evaluate(() =>
          document.body.getAttribute('data-visual-error'),
        );
        expect(failure, 'scene failed to settle').toBeNull();
        expect(
          await page.evaluate(() => document.body.getAttribute('flt-renderer')),
        ).toBe(renderers[browserName]);
        if (browserName === 'chromium') {
          expect(await page.evaluate(() => self.crossOriginIsolated)).toBe(true);
        }

        let shot = await page.screenshot();
        let unstable = { pixels: 0 };
        for (let i = 0; i < stableTries; i++) {
          await page.waitForTimeout(400);
          const next = await page.screenshot();
          unstable = diff(decode(shot), decode(next));
          shot = next;
          if (unstable.pixels === 0) break;
        }
        mkdirSync(join(results, browserName), { recursive: true });
        if (unstable.pixels > 0) {
          writeFileSync(
            join(results, browserName, `${name}-unstable.png`),
            PNG.sync.write(unstable.image),
          );
        }
        expect(unstable.pixels, 'scene still moving between captures').toBe(0);
        expect(blocked, 'requests left the local server').toEqual([]);
        expect(errors).toEqual([]);

        expect(
          await page.evaluate(() => document.body.getAttribute('data-visual-error')),
          'Flutter reported an error',
        ).toBeNull();

        const golden = join(goldens, browserName, `${name}.png`);
        if (update) {
          mkdirSync(dirname(golden), { recursive: true });
          writeFileSync(golden, shot);
          return;
        }
        if (!existsSync(golden)) {
          writeFileSync(join(results, browserName, `${name}-actual.png`), shot);
          throw new Error(`no golden for ${name}: run make visual-update`);
        }
        const want = decode(readFileSync(golden));
        const got = decode(shot);
        const { pixels, image } = diff(want, got);
        const ratio = pixels / (want.width * want.height);
        if (ratio > maxDiffRatio) {
          const out = join(results, browserName);
          writeFileSync(join(out, `${name}-expected.png`), PNG.sync.write(want));
          writeFileSync(join(out, `${name}-actual.png`), shot);
          if (image) writeFileSync(join(out, `${name}-diff.png`), PNG.sync.write(image));
        }
        expect(ratio, `${name} differs from its golden`).toBeLessThanOrEqual(maxDiffRatio);
      });
    }
  }
}
