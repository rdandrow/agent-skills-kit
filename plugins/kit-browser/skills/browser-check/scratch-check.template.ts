// Standalone scratch browser check. Copy into the repo's Playwright testDir as
// `_scratch-<name>.spec.ts` (or `.check.ts`, whatever the config's testMatch picks up),
// edit BASE_URL / PATHS / OUT, run it, Read the screenshots, then delete it.
// Depends only on @playwright/test, so it works in repos without a browser harness.
import { expect, test, type Page } from '@playwright/test';

const BASE_URL = process.env.CHECK_BASE_URL ?? 'http://localhost:5173';
const PATHS = (process.env.CHECK_PATHS ?? '/').split(/[\s,]+/).filter(Boolean);
const OUT = process.env.CHECK_OUT ?? 'test-results/scratch-check';

const VARIANTS = [
	{ name: 'desktop-light', viewport: { width: 1280, height: 800 }, colorScheme: 'light' },
	{ name: 'desktop-dark', viewport: { width: 1280, height: 800 }, colorScheme: 'dark' },
	{ name: 'phone-light', viewport: { width: 390, height: 844 }, colorScheme: 'light' },
	{ name: 'phone-dark', viewport: { width: 390, height: 844 }, colorScheme: 'dark' },
] as const;

/** Collects console errors, uncaught exceptions, failed requests, and 4xx/5xx responses. */
function watchPage(page: Page): string[] {
	const problems: string[] = [];
	page.on('console', (m) => m.type() === 'error' && problems.push(`console: ${m.text()}`));
	page.on('pageerror', (e) => problems.push(`pageerror: ${e.message}`));
	page.on('requestfailed', (r) => problems.push(`requestfailed: ${r.url()} ${r.failure()?.errorText}`));
	page.on('response', (r) => r.status() >= 400 && problems.push(`http ${r.status()}: ${r.url()}`));
	return problems;
}

const slug = (p: string) => p.replace(/^\/|\/$/g, '').replace(/[^\w-]+/g, '_') || 'home';

for (const variant of VARIANTS) {
	for (const path of PATHS) {
		test(`${path} renders cleanly (${variant.name})`, async ({ page }) => {
			const problems = watchPage(page);
			await page.setViewportSize(variant.viewport);
			await page.emulateMedia({ colorScheme: variant.colorScheme, reducedMotion: 'reduce' });

			const response = await page.goto(new URL(path, BASE_URL).toString());

			expect(response?.status(), 'status').toBeLessThan(400);
			await expect(page.locator('body')).toBeVisible();
			// Wait for a real state instead of sleeping. Replace with something page-specific,
			// e.g. await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
			await page.screenshot({
				path: `${OUT}/${slug(path)}-${variant.name}.png`,
				fullPage: process.env.CHECK_FULL_PAGE !== '0',
				animations: 'disabled',
			});
			expect(problems, 'console/network problems').toEqual([]);
		});
	}
}

// Scripted interaction example: open something, assert its state, then capture it.
// test('menu opens on phone', async ({ page }) => {
// 	const problems = watchPage(page);
// 	await page.setViewportSize({ width: 390, height: 844 });
// 	await page.goto(BASE_URL);
// 	await page.getByRole('button', { name: 'Open menu' }).click();
// 	await expect(page.getByRole('navigation', { name: 'Main' })).toBeVisible();
// 	await page.screenshot({ path: `${OUT}/menu-open-phone.png`, animations: 'disabled' });
// 	expect(problems).toEqual([]);
// });
