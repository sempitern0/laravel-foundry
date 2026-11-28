// Interface smoke test in Chrome (docs/APPLICATION_CI.md § Interface smoke test).
// For each configured page: it must open without redirecting elsewhere (a protected URL that
// lands on the login answers 200 too), show the expected text or element, have no horizontal
// overflow at 360 and 1280 px, no browser errors and no serious axe findings, in light and dark.
// Usage: node ui-smoke.cjs CONFIG.json BASE_URL   (puppeteer-core and axe-core installed beside it)
const fs = require('node:fs');
const puppeteer = require('puppeteer-core');

const [configPath, base = 'http://127.0.0.1:8080'] = process.argv.slice(2);
const config = JSON.parse(fs.readFileSync(configPath, 'utf8'));
const pages = config.pages || [];
const ignored = new Set(config.axeIgnore || []);
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));

async function logIn(page, login) {
    await page.goto(base + (login.path || '/login'), {waitUntil: 'networkidle2'});
    await page.type(login.emailField || 'input[name=email]', login.email);
    await page.type(login.passwordField || 'input[name=password]', login.password);
    await Promise.all([page.waitForNavigation({waitUntil: 'networkidle2'}), page.click(login.submit || 'button[type=submit]')]);
}

(async () => {
    if (!pages.length) throw new Error(configPath + ': "pages" is empty');
    const browser = await puppeteer.launch({executablePath: process.env.CHROME_PATH || '/usr/bin/google-chrome', args: ['--no-sandbox']});
    const failures = [];
    try {
        const page = await browser.newPage();
        const errors = [];
        page.on('pageerror', error => errors.push(error.message));
        page.on('console', message => { if (message.type() === 'error') errors.push(message.text()); });
        let loggedIn = false;
        for (const entry of pages) {
            if (entry.auth && !loggedIn) {
                if (!config.login) throw new Error(entry.path + ' needs "login" in ' + configPath);
                await logIn(page, config.login);
                loggedIn = true;
            }
            await page.setViewport({width: 1280, height: 860});
            const response = await page.goto(base + entry.path, {waitUntil: 'networkidle2'});
            const landed = new URL(page.url()).pathname;
            if (landed !== new URL(base + entry.path).pathname) failures.push(entry.path + ': redirected to ' + landed);
            if (response && response.status() >= 400) failures.push(entry.path + ': HTTP ' + response.status());
            if (entry.expect && !(await page.evaluate(() => document.body.innerText)).includes(entry.expect)) {
                failures.push(entry.path + ': missing text «' + entry.expect + '»');
            }
            if (entry.selector && !(await page.$(entry.selector))) failures.push(entry.path + ': missing element ' + entry.selector);
            for (const width of [360, 1280]) {
                await page.setViewport({width, height: 860});
                for (const scheme of ['light', 'dark']) {
                    errors.length = 0;
                    await page.emulateMediaFeatures([{name: 'prefers-color-scheme', value: scheme}, {name: 'prefers-reduced-motion', value: 'reduce'}]);
                    await page.reload({waitUntil: 'networkidle2'});
                    await wait(100);
                    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > innerWidth + 1);
                    await page.addScriptTag({path: require.resolve('axe-core/axe.min.js')});
                    const findings = await page.evaluate(async () => (await axe.run()).violations
                        .filter(v => v.impact === 'critical' || v.impact === 'serious')
                        .map(v => ({id: v.id, text: v.id + ' (' + v.impact + '): ' + v.nodes.slice(0, 2).map(n => n.target.join(' ')).join(' | ')})));
                    const label = entry.path + ' ' + width + 'px ' + scheme;
                    const kept = findings.filter(f => !ignored.has(f.id));
                    console.log(label + ': axe ' + kept.length + ', overflow ' + (overflow ? 'YES' : 'no') + ', errors ' + errors.length);
                    kept.forEach(f => failures.push(label + ': ' + f.text));
                    if (overflow) failures.push(label + ': horizontal overflow');
                    errors.forEach(e => failures.push(label + ': browser error ' + e));
                }
            }
        }
    } finally {
        await browser.close();
    }
    if (failures.length) {
        console.error('UI smoke test failed:\n' + failures.join('\n'));
        process.exit(1);
    }
    console.log('PASS UI smoke test: ' + pages.map(p => p.path).join(', '));
})().catch(error => { console.error(error); process.exit(1); });
