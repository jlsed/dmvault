#!/usr/bin/env node

const target = process.argv[2];

if (!target) {
	console.error('Usage: node scripts/check-security-headers.mjs <base-url>');
	process.exit(1);
}

const base = target.replace(/\/$/, '');
const failures = [];

const REQUIRED_HEADERS = {
	'x-content-type-options': 'nosniff',
	'referrer-policy': 'strict-origin-when-cross-origin',
	'x-frame-options': 'DENY',
	'cross-origin-opener-policy': 'same-origin-allow-popups'
};

function directive(csp, name) {
	return (
		csp
			.split(';')
			.map((part) => part.trim())
			.find((part) => part.startsWith(`${name} `)) ?? ''
	);
}

function checkHeaders(response, label) {
	for (const [name, expected] of Object.entries(REQUIRED_HEADERS)) {
		const actual = response.headers.get(name);
		if (actual !== expected) {
			failures.push(`${label}: expected ${name}: ${expected}, received ${actual ?? '<missing>'}`);
		}
	}

	const permissions = response.headers.get('permissions-policy') ?? '';
	for (const feature of ['camera=()', 'geolocation=()', 'microphone=()']) {
		if (!permissions.includes(feature)) {
			failures.push(`${label}: permissions-policy is missing ${feature}`);
		}
	}
}

function checkCsp(response, label, html) {
	const csp = response.headers.get('content-security-policy') ?? '';

	if (!csp) {
		failures.push(`${label}: Content-Security-Policy is missing`);
		return;
	}

	const scriptSrc = directive(csp, 'script-src');
	const nonce = scriptSrc.match(/'nonce-([^']+)'/)?.[1];

	if (!nonce) failures.push(`${label}: script-src has no nonce`);
	if (scriptSrc.includes("'unsafe-inline'")) {
		failures.push(`${label}: script-src must not contain unsafe-inline`);
	}
	if (!scriptSrc.includes("'wasm-unsafe-eval'")) {
		failures.push(`${label}: script-src must allow wasm-unsafe-eval`);
	}
	if (html && nonce && !html.includes(`nonce="${nonce}"`)) {
		failures.push(`${label}: inline scripts do not carry the response nonce`);
	}
	if (directive(csp, 'script-src-attr') !== "script-src-attr 'none'") {
		failures.push(`${label}: script-src-attr must be 'none'`);
	}
	if (!directive(csp, 'frame-ancestors').endsWith("'none'")) {
		failures.push(`${label}: frame-ancestors must be 'none'`);
	}
	if (!directive(csp, 'object-src').endsWith("'none'")) {
		failures.push(`${label}: object-src must be 'none'`);
	}
	if (!directive(csp, 'report-uri').endsWith('/api/csp-report')) {
		failures.push(`${label}: report-uri must point at /api/csp-report`);
	}
}

async function get(path) {
	const response = await fetch(`${base}${path}`, { redirect: 'manual' });
	const contentType = response.headers.get('content-type') ?? '';
	const html = contentType.includes('text/html') ? await response.text() : '';
	return { response, html };
}

const home = await get('/');
checkHeaders(home.response, '/');
checkCsp(home.response, '/', home.html);

const login = await get('/login');
checkHeaders(login.response, '/login');
checkCsp(login.response, '/login', login.html);

const redirect = await fetch(`${base}/dashboard`, { redirect: 'manual' });
checkHeaders(redirect, '/dashboard redirect');
if (redirect.status !== 303) {
	failures.push(`/dashboard redirect: expected 303, received ${redirect.status}`);
}

const notFound = await get('/__security-header-check__');
checkHeaders(notFound.response, '/404');
checkCsp(notFound.response, '/404', notFound.html);

const staticAsset = await fetch(`${base}/robots.txt`, { redirect: 'manual' });
checkHeaders(staticAsset, '/robots.txt');
if (staticAsset.status !== 200) {
	failures.push(`/robots.txt: expected 200, received ${staticAsset.status}`);
}

if (failures.length > 0) {
	console.error(failures.join('\n'));
	process.exit(1);
}

console.log(`Security headers look correct for ${base}`);
