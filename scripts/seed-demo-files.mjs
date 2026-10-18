import { readFileSync, writeFileSync } from 'node:fs';
import crypto from 'node:crypto';
import { jsPDF } from 'jspdf';

const ENV_PATH = new URL('../.env', import.meta.url);
const env = Object.fromEntries(
	readFileSync(ENV_PATH, 'utf8')
		.split(/\r?\n/)
		.filter((line) => line.trim() && !line.trim().startsWith('#'))
		.map((line) => {
			const idx = line.indexOf('=');
			return [line.slice(0, idx).trim(), line.slice(idx + 1).trim()];
		})
);

const SUPABASE_URL = env.PUBLIC_SUPABASE_URL;
const SECRET_KEY = env.SUPABASE_SECRET_KEY;
if (!SUPABASE_URL || !SECRET_KEY) {
	console.error('Missing PUBLIC_SUPABASE_URL or SUPABASE_SECRET_KEY in .env');
	process.exit(1);
}

const FILE_BUCKET = 'application-files';

const FILES = [
	{
		fileId: 'd9000000-0000-4000-8000-000000000801',
		applicationId: 'd2000000-0000-4000-8000-000000000101',
		applicationNumber: '1-2026-000101',
		applicationTitle: 'Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping',
		client: 'Bayanihan Robotics Corp.',
		fileName: 'Warehouse Drone - Specification.pdf',
		category: 'Specification',
		kind: 'pdf',
		uploaderId: 'f0df3f63-097d-4a8e-b72c-d45784a87102',
		uploaderName: 'M. J. Torreja',
		daysAgo: 118
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000802',
		applicationId: 'd2000000-0000-4000-8000-000000000101',
		applicationNumber: '1-2026-000101',
		applicationTitle: 'Autonomous Warehouse Inventory Drone with Vision-Based Shelf Mapping',
		client: 'Bayanihan Robotics Corp.',
		fileName: 'Warehouse Drone - Claims.pdf',
		category: 'Claims',
		kind: 'pdf',
		uploaderId: 'f0df3f63-097d-4a8e-b72c-d45784a87102',
		uploaderName: 'M. J. Torreja',
		daysAgo: 116
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000803',
		applicationId: 'd2000000-0000-4000-8000-000000000105',
		applicationNumber: '1-2026-000105',
		applicationTitle: 'AI-Assisted Rice Leaf Disease Detection Using Multispectral Imaging',
		client: 'Mabuhay AgriTech Inc.',
		fileName: 'Rice Disease Detection - Granted Specification.pdf',
		category: 'Specification',
		kind: 'pdf',
		uploaderId: 'f0df3f63-097d-4a8e-b72c-d45784a87102',
		uploaderName: 'M. J. Torreja',
		daysAgo: 210
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000804',
		applicationId: 'd2000000-0000-4000-8000-000000000110',
		applicationNumber: '1-2026-000110',
		applicationTitle: 'Real-Time Cold Chain Monitoring System for Reefer Containers',
		client: 'Skyline Logistics PH',
		fileName: 'Cold Chain Monitoring - Office Action Response.pdf',
		category: 'Official Action',
		kind: 'pdf',
		uploaderId: 'f0df3f63-097d-4a8e-b72c-d45784a87102',
		uploaderName: 'M. J. Torreja',
		daysAgo: 30
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000805',
		applicationId: 'd2000000-0000-4000-8000-000000000114',
		applicationNumber: '4-2026-000414',
		applicationTitle: 'CEBU PACIFIC FOODS',
		client: 'Cebu Pacific Foods Manufacturing',
		fileName: 'CEBU PACIFIC FOODS - Registrability Response.pdf',
		category: 'Official Action',
		kind: 'pdf',
		uploaderId: '416728bb-dccc-4ed7-8b75-b8866b21d3cc',
		uploaderName: 'E. N. Dellava',
		daysAgo: 28
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000806',
		applicationId: 'd2000000-0000-4000-8000-000000000118',
		applicationNumber: '5-2026-000518',
		applicationTitle: 'Lakbay Travel Booking Platform v2.0',
		client: 'Lakbay Digital Media',
		fileName: 'Lakbay Platform - Certificate of Registration.pdf',
		category: 'Other',
		kind: 'pdf',
		uploaderId: '5efc6e98-09ae-4ad9-9030-8b8920c3424f',
		uploaderName: 'G. V. Ong',
		daysAgo: 100
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000807',
		applicationId: 'd2000000-0000-4000-8000-000000000120',
		applicationNumber: '4-2026-000420',
		applicationTitle: 'LAKBAY',
		client: 'Lakbay Digital Media',
		fileName: 'LAKBAY - Specimen Sheet.pdf',
		category: 'Other',
		kind: 'pdf',
		uploaderId: '416728bb-dccc-4ed7-8b75-b8866b21d3cc',
		uploaderName: 'E. N. Dellava',
		daysAgo: 45
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000808',
		applicationId: 'd2000000-0000-4000-8000-000000000130',
		applicationNumber: '1-2026-000130',
		applicationTitle: 'Herbal Mosquito Repellent Formulation from Lemongrass and Eucalyptus',
		client: 'Maria Clara Santos',
		fileName: 'Mosquito Repellent - Specification.pdf',
		category: 'Specification',
		kind: 'pdf',
		uploaderId: 'f0df3f63-097d-4a8e-b72c-d45784a87102',
		uploaderName: 'M. J. Torreja',
		daysAgo: 105
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000809',
		applicationId: 'd2000000-0000-4000-8000-000000000131',
		applicationNumber: '4-2026-000431',
		applicationTitle: 'TANAKA PRECISION',
		client: 'Kenji Tanaka',
		fileName: 'TANAKA PRECISION - Filing Receipt.pdf',
		category: 'Other',
		kind: 'pdf',
		uploaderId: '416728bb-dccc-4ed7-8b75-b8866b21d3cc',
		uploaderName: 'E. N. Dellava',
		daysAgo: 6
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000810',
		applicationId: 'd2000000-0000-4000-8000-000000000134',
		applicationNumber: '4-2025-000377',
		applicationTitle: 'PACIFIC TRADERS',
		client: 'Pacific Traders Co. Ltd.',
		fileName: 'PACIFIC TRADERS - Registration Certificate.pdf',
		category: 'Other',
		kind: 'pdf',
		uploaderId: '416728bb-dccc-4ed7-8b75-b8866b21d3cc',
		uploaderName: 'E. N. Dellava',
		daysAgo: 360,
		archived: true,
		archivedAtDaysAgo: 11
	},
	{
		fileId: 'd9000000-0000-4000-8000-000000000811',
		applicationId: 'd2000000-0000-4000-8000-000000000119',
		applicationNumber: '5-2026-000519',
		applicationTitle: 'Kalinaw: Original Meditation Soundtrack',
		client: 'Lakbay Digital Media',
		fileName: 'Kalinaw - Track List and Deed of Assignment.txt',
		category: 'Declaration',
		kind: 'text',
		uploaderId: '5efc6e98-09ae-4ad9-9030-8b8920c3424f',
		uploaderName: 'G. V. Ong',
		daysAgo: 10
	}
];

function buildPdfContent(file) {
	const doc = new jsPDF({ unit: 'pt', format: 'a4' });
	const margin = 54;
	const width = doc.internal.pageSize.getWidth() - margin * 2;
	let y = 64;

	doc.setFont('helvetica', 'bold');
	doc.setFontSize(16);
	doc.text(doc.splitTextToSize(file.applicationTitle, width), margin, y);
	y += 26;

	doc.setFont('helvetica', 'normal');
	doc.setFontSize(10);
	doc.setTextColor(90, 90, 90);
	doc.text(`Application No: ${file.applicationNumber}`, margin, y);
	y += 14;
	doc.text(`Client: ${file.client}`, margin, y);
	y += 14;
	doc.text(`Document: ${file.category}`, margin, y);
	y += 22;

	doc.setTextColor(20, 20, 20);
	doc.setFontSize(11);
	const paragraphs = [
		`This document forms part of the confidential prosecution file for ${file.applicationTitle}.`,
		'Prepared by DMV IP Consultancy for Intellectual Property Office of the Philippines (IPOPHL) proceedings.',
		'CONFIDENTIAL - Contains privileged client information. Unauthorized disclosure is prohibited.',
		'This demo document is stored encrypted at rest in the DMVault secure file vault and is covered by the file integrity and chain-of-custody ledger.'
	];
	for (const paragraph of paragraphs) {
		const lines = doc.splitTextToSize(paragraph, width);
		doc.text(lines, margin, y);
		y += lines.length * 15 + 10;
	}

	return Buffer.from(doc.output('arraybuffer'));
}

function buildTextContent(file) {
	return Buffer.from(
		[
			`${file.applicationTitle}`,
			`Application No: ${file.applicationNumber}`,
			`Client: ${file.client}`,
			'',
			'1. Kalinaw (Main Theme) - 4:12',
			'2. Dalampasigan - 3:48',
			'3. Buwan at Bituin - 5:02',
			'4. Ulan sa Umaga - 4:35',
			'',
			'Deed of assignment executed by the composer in favor of Lakbay Digital Media.',
			'CONFIDENTIAL - demo document stored in the DMVault encrypted file vault.'
		].join('\n')
	);
}

function importPublicKey(hex) {
	const raw = Buffer.from(hex, 'hex');
	const der = Buffer.concat([Buffer.from('302a300506032b656e032100', 'hex'), raw]);
	return crypto.createPublicKey({ key: der, format: 'der', type: 'spki' });
}

function aesGcmEncrypt(key, nonce, plaintext) {
	const cipher = crypto.createCipheriv('aes-256-gcm', key, nonce);
	return Buffer.concat([cipher.update(plaintext), cipher.final(), cipher.getAuthTag()]);
}

function aesGcmDecrypt(key, nonce, ciphertext) {
	const data = ciphertext.subarray(0, ciphertext.length - 16);
	const tag = ciphertext.subarray(ciphertext.length - 16);
	const decipher = crypto.createDecipheriv('aes-256-gcm', key, nonce);
	decipher.setAuthTag(tag);
	return Buffer.concat([decipher.update(data), decipher.final()]);
}

function sha256Hex(data) {
	return crypto.createHash('sha256').update(data).digest('hex');
}

function wrapDek(dek, recipient) {
	const recipientKey = importPublicKey(recipient.public_key);
	const ephemeral = crypto.generateKeyPairSync('x25519');
	const shared = crypto.diffieHellman({
		privateKey: ephemeral.privateKey,
		publicKey: recipientKey
	});
	const nonce = crypto.randomBytes(12);
	const encrypted = aesGcmEncrypt(shared, nonce, dek);
	const ephemeralPublicRaw = ephemeral.publicKey
		.export({ type: 'spki', format: 'der' })
		.subarray(12);
	return {
		user_id: recipient.user_id,
		encrypted_dek: encrypted.toString('hex'),
		dek_nonce: nonce.toString('hex'),
		ephemeral_public_key: ephemeralPublicRaw.toString('hex')
	};
}

async function fetchRecipients() {
	if (process.env.DEMO_RECIPIENTS) {
		return JSON.parse(process.env.DEMO_RECIPIENTS);
	}
	const response = await fetch(`${SUPABASE_URL}/rest/v1/rpc/list_key_directory`, {
		method: 'POST',
		headers: {
			apikey: SECRET_KEY,
			Authorization: `Bearer ${SECRET_KEY}`,
			'Content-Type': 'application/json',
			'Content-Profile': 'api'
		},
		body: JSON.stringify({})
	});
	if (!response.ok) {
		const body = await response.text();
		throw new Error(`list_key_directory failed (${response.status}): ${body.slice(0, 300)}`);
	}
	const rows = await response.json();
	return rows
		.map((row) => ({
			user_id: row.user_id,
			public_key: row.public_key,
			first_name: row.first_name,
			last_name: row.last_name
		}))
		.filter((row) => typeof row.public_key === 'string' && row.public_key.length === 64);
}

async function uploadCiphertext(fileId, ciphertext) {
	const response = await fetch(`${SUPABASE_URL}/storage/v1/object/${FILE_BUCKET}/${fileId}/1`, {
		method: 'POST',
		headers: {
			apikey: SECRET_KEY,
			Authorization: `Bearer ${SECRET_KEY}`,
			'Content-Type': 'application/octet-stream',
			'x-upsert': 'true'
		},
		body: ciphertext
	});
	if (!response.ok) {
		const body = await response.text();
		throw new Error(
			`Storage upload failed for ${fileId} (${response.status}): ${body.slice(0, 300)}`
		);
	}
}

function sqlString(value) {
	if (value === null || value === undefined) return 'NULL';
	return `'${String(value).replace(/'/g, "''")}'`;
}

function buildSql(manifest) {
	const lines = [];
	lines.push('BEGIN;');
	lines.push(
		"DELETE FROM private.file_integrity_scan_results WHERE scan_id::text LIKE 'db000000-%' OR result_id::text LIKE 'dc000000-%';"
	);
	lines.push("DELETE FROM private.file_integrity_scans WHERE scan_id::text LIKE 'db000000-%';");
	lines.push("DELETE FROM private.file_ledger WHERE block_id::text LIKE 'da000000-%';");
	lines.push("DELETE FROM private.file_dek WHERE dek_id::text LIKE 'dd000000-%';");
	lines.push("DELETE FROM private.file_metadata WHERE file_id::text LIKE 'd9000000-%';");
	lines.push(
		"DELETE FROM private.audit_logs WHERE log_id::text LIKE 'd8000000-%' AND event_type IN ('UPLOAD_FILE','DECRYPT_FILE','ARCHIVE_FILE');"
	);

	lines.push(
		'INSERT INTO private.file_metadata (file_id, application_id, uploader_id, file_name, mime_type, size, storage_path, original_hash, file_nonce, current_version, is_archived, archived_at, created_at, updated_at, category, encrypted_hash, uploader_name) VALUES'
	);
	lines.push(
		manifest.files
			.map((file) => {
				const archivedAt = file.archived
					? `now() - interval '${file.archivedAtDaysAgo} days'`
					: 'NULL';
				return `(${sqlString(file.fileId)}::uuid, ${sqlString(file.applicationId)}::uuid, ${sqlString(file.uploaderId)}::uuid, ${sqlString(file.fileName)}, ${sqlString(file.mimeType)}, ${file.size}, ${sqlString(file.storagePath)}, ${sqlString(file.originalHash)}, ${sqlString(file.fileNonce)}, 1, ${file.archived ? 'true' : 'false'}, ${archivedAt}, now() - interval '${file.daysAgo} days', now() - interval '${file.daysAgo} days', ${sqlString(file.category)}::private.file_category, ${sqlString(file.encryptedHash)}, ${sqlString(file.uploaderName)})`;
			})
			.join(',\n') + ';'
	);

	lines.push(
		'INSERT INTO private.file_dek (dek_id, file_id, user_id, encrypted_dek, dek_nonce, ephemeral_public_key, created_at) VALUES'
	);
	lines.push(
		manifest.deks
			.map(
				(dek) =>
					`(${sqlString(dek.dek_id)}::uuid, ${sqlString(dek.file_id)}::uuid, ${sqlString(dek.user_id)}::uuid, ${sqlString(dek.encrypted_dek)}, ${sqlString(dek.dek_nonce)}, ${sqlString(dek.ephemeral_public_key)}, now() - interval '${dek.daysAgo} days')`
			)
			.join(',\n') + ';'
	);

	lines.push(
		'INSERT INTO private.file_ledger (block_id, file_id, sequence, previous_block, hash, uploader_id, timestamp_ms, file_hash, created_at, uploader_name) VALUES'
	);
	lines.push(
		manifest.ledger
			.map(
				(block) =>
					`(${sqlString(block.block_id)}::uuid, ${sqlString(block.file_id)}::uuid, 1, '0', ${sqlString(block.hash)}, ${sqlString(block.uploader_id)}::uuid, ${block.timestampMs}, ${sqlString(block.file_hash)}, now() - interval '${block.daysAgo} days', ${sqlString(block.uploader_name)})`
			)
			.join(',\n') + ';'
	);

	lines.push(
		'INSERT INTO private.file_integrity_scans (scan_id, status, triggered_by, started_at, completed_at, duration_seconds, files_total, files_verified, files_mismatched, files_missing, files_errored, files_no_baseline, error_message) VALUES'
	);
	lines.push(
		manifest.scans
			.map(
				(scan) =>
					`(${sqlString(scan.scan_id)}::uuid, ${sqlString(scan.status)}, ${sqlString(scan.triggered_by)}, now() - interval '${scan.startedDaysAgo} days', now() - interval '${scan.completedDaysAgo} days', ${scan.durationSeconds}, ${scan.filesTotal}, ${scan.filesVerified}, ${scan.filesMismatched}, ${scan.filesMissing}, 0, 0, NULL)`
			)
			.join(',\n') + ';'
	);

	lines.push(
		'INSERT INTO private.file_integrity_scan_results (result_id, scan_id, file_id, file_name, storage_path, version, expected_hash, actual_hash, status, size_bytes, error_message, created_at) VALUES'
	);
	lines.push(
		manifest.scanResults
			.map(
				(result) =>
					`(${sqlString(result.result_id)}::uuid, ${sqlString(result.scan_id)}::uuid, ${sqlString(result.file_id)}::uuid, ${sqlString(result.file_name)}, ${sqlString(result.storage_path)}, 1, ${sqlString(result.expected_hash)}, ${result.actualHash === null ? 'NULL' : sqlString(result.actualHash)}, ${sqlString(result.status)}, ${result.size_bytes}, NULL, now() - interval '${result.daysAgo} days')`
			)
			.join(',\n') + ';'
	);

	lines.push(
		'INSERT INTO private.audit_logs (log_id, actor_id, details, severity_level, ip_address, event_type, changes, "timestamp") VALUES'
	);
	lines.push(
		manifest.auditLogs
			.map(
				(log) =>
					`(${sqlString(log.log_id)}::uuid, ${sqlString(log.actor_id)}::uuid, ${sqlString(log.details)}, ${sqlString(log.severity)}, ${sqlString(log.ip)}::inet, ${sqlString(log.eventType)}, NULL, now() - interval '${log.daysAgo} days')`
			)
			.join(',\n') + ';'
	);

	lines.push('COMMIT;');
	return lines.join('\n');
}

const recipients = await fetchRecipients();
if (recipients.length === 0) {
	console.error('No key-holding recipients found.');
	process.exit(1);
}

const manifest = {
	files: [],
	deks: [],
	ledger: [],
	auditLogs: [],
	scans: [],
	scanResults: []
};

let dekCounter = 1201;
let ledgerCounter = 901;
let auditCounter = 1901;
let resultCounter = 1101;

for (const file of FILES) {
	const plaintext = file.kind === 'pdf' ? buildPdfContent(file) : buildTextContent(file);
	const dek = crypto.randomBytes(32);
	const fileNonce = crypto.randomBytes(12);
	const ciphertext = aesGcmEncrypt(dek, fileNonce, plaintext);
	const decrypted = aesGcmDecrypt(dek, fileNonce, ciphertext);
	const originalHash = sha256Hex(plaintext);
	if (sha256Hex(decrypted) !== originalHash) {
		throw new Error(`Self-check failed for ${file.fileName}`);
	}
	const encryptedHash = sha256Hex(ciphertext);

	await uploadCiphertext(file.fileId, ciphertext);
	console.log(`uploaded ${file.fileName} (${ciphertext.length} bytes)`);

	const timestampMs = Date.now() - file.daysAgo * 86_400_000;
	const ledgerHash = sha256Hex(`${file.uploaderId}-${timestampMs}-${originalHash}-0`);

	manifest.files.push({
		...file,
		mimeType: file.kind === 'pdf' ? 'application/pdf' : 'text/plain',
		size: plaintext.length,
		storagePath: `${file.fileId}/1`,
		originalHash,
		encryptedHash,
		fileNonce: fileNonce.toString('hex')
	});

	for (const recipient of recipients) {
		manifest.deks.push({
			dek_id: `dd000000-0000-4000-8000-${String(dekCounter++).padStart(12, '0')}`,
			file_id: file.fileId,
			user_id: recipient.user_id,
			daysAgo: file.daysAgo,
			...wrapDek(dek, recipient)
		});
	}

	manifest.ledger.push({
		block_id: `da000000-0000-4000-8000-${String(ledgerCounter++).padStart(12, '0')}`,
		file_id: file.fileId,
		hash: ledgerHash,
		uploader_id: file.uploaderId,
		uploader_name: file.uploaderName,
		timestampMs,
		file_hash: originalHash,
		daysAgo: file.daysAgo
	});

	manifest.auditLogs.push({
		log_id: `d8000000-0000-4000-8000-${String(auditCounter++).padStart(12, '0')}`,
		actor_id: file.uploaderId,
		details: `${file.uploaderName} uploaded file "${file.fileName}" (v1)`,
		severity: 'notice',
		ip: '203.177.45.50',
		eventType: 'UPLOAD_FILE',
		daysAgo: file.daysAgo
	});

	if (file.archived) {
		manifest.auditLogs.push({
			log_id: `d8000000-0000-4000-8000-${String(auditCounter++).padStart(12, '0')}`,
			actor_id: file.uploaderId,
			details: `${file.uploaderName} archived file "${file.fileName}"`,
			severity: 'warning',
			ip: '203.177.45.50',
			eventType: 'ARCHIVE_FILE',
			daysAgo: file.archivedAtDaysAgo
		});
	}
}

const decryptActors = [
	{ id: 'f0df3f63-097d-4a8e-b72c-d45784a87102', name: 'M. J. Torreja', fileIndex: 0, daysAgo: 100 },
	{ id: '416728bb-dccc-4ed7-8b75-b8866b21d3cc', name: 'E. N. Dellava', fileIndex: 4, daysAgo: 20 },
	{ id: '5efc6e98-09ae-4ad9-9030-8b8920c3424f', name: 'G. V. Ong', fileIndex: 5, daysAgo: 90 },
	{ id: 'f0df3f63-097d-4a8e-b72c-d45784a87102', name: 'M. J. Torreja', fileIndex: 7, daysAgo: 50 },
	{ id: '416728bb-dccc-4ed7-8b75-b8866b21d3cc', name: 'E. N. Dellava', fileIndex: 8, daysAgo: 4 },
	{
		id: '5efc6e98-09ae-4ad9-9030-8b8920c3424f',
		name: 'G. V. Ong',
		fileIndex: 1,
		daysAgo: 2
	}
];
for (const actor of decryptActors) {
	const file = manifest.files[actor.fileIndex];
	manifest.auditLogs.push({
		log_id: `d8000000-0000-4000-8000-${String(auditCounter++).padStart(12, '0')}`,
		actor_id: actor.id,
		details: `${actor.name} decrypted file "${file.fileName}" (v1)`,
		severity: 'notice',
		ip: '203.177.45.51',
		eventType: 'DECRYPT_FILE',
		daysAgo: actor.daysAgo
	});
}

const scanCounterIds = [1001, 1002, 1003, 1004, 1005, 1006, 1007, 1008];
const scanPlan = [
	{
		startedDaysAgo: 88,
		completedDaysAgo: 88,
		durationSeconds: 6,
		filesTotal: 9,
		filesVerified: 9,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'schedule'
	},
	{
		startedDaysAgo: 74,
		completedDaysAgo: 74,
		durationSeconds: 5,
		filesTotal: 9,
		filesVerified: 9,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'schedule'
	},
	{
		startedDaysAgo: 60,
		completedDaysAgo: 60,
		durationSeconds: 7,
		filesTotal: 10,
		filesVerified: 10,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'manual'
	},
	{
		startedDaysAgo: 45,
		completedDaysAgo: 45,
		durationSeconds: 8,
		filesTotal: 10,
		filesVerified: 8,
		filesMismatched: 1,
		filesMissing: 1,
		triggeredBy: 'schedule'
	},
	{
		startedDaysAgo: 30,
		completedDaysAgo: 30,
		durationSeconds: 5,
		filesTotal: 10,
		filesVerified: 10,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'schedule'
	},
	{
		startedDaysAgo: 14,
		completedDaysAgo: 14,
		durationSeconds: 4,
		filesTotal: 10,
		filesVerified: 10,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'schedule'
	},
	{
		startedDaysAgo: 7,
		completedDaysAgo: 7,
		durationSeconds: 4,
		filesTotal: 10,
		filesVerified: 10,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'manual'
	},
	{
		startedDaysAgo: 0,
		completedDaysAgo: 0,
		durationSeconds: 3,
		filesTotal: 10,
		filesVerified: 10,
		filesMismatched: 0,
		filesMissing: 0,
		triggeredBy: 'schedule'
	}
];
manifest.scans = scanPlan.map((scan, index) => ({
	scan_id: `db000000-0000-4000-8000-${String(scanCounterIds[index]).padStart(12, '0')}`,
	status: 'completed',
	triggered_by: scan.triggeredBy,
	...scan
}));

const latestScanId = manifest.scans[manifest.scans.length - 1].scan_id;
const alertScanId = manifest.scans[3].scan_id;
for (const file of manifest.files) {
	if (file.archived) continue;
	manifest.scanResults.push({
		result_id: `dc000000-0000-4000-8000-${String(resultCounter++).padStart(12, '0')}`,
		scan_id: latestScanId,
		file_id: file.fileId,
		file_name: file.fileName,
		storage_path: file.storagePath,
		expected_hash: file.encryptedHash,
		actualHash: file.encryptedHash,
		status: 'verified',
		size_bytes: file.size,
		daysAgo: 1
	});
}
const mismatchFile = manifest.files[4];
const missingFile = manifest.files[9];
manifest.scanResults.push({
	result_id: `dc000000-0000-4000-8000-${String(resultCounter++).padStart(12, '0')}`,
	scan_id: alertScanId,
	file_id: mismatchFile.fileId,
	file_name: mismatchFile.fileName,
	storage_path: mismatchFile.storagePath,
	expected_hash: mismatchFile.encryptedHash,
	actualHash: sha256Hex(Buffer.from('tampered')),
	status: 'mismatch',
	size_bytes: mismatchFile.size,
	daysAgo: 45
});
manifest.scanResults.push({
	result_id: `dc000000-0000-4000-8000-${String(resultCounter++).padStart(12, '0')}`,
	scan_id: alertScanId,
	file_id: missingFile.fileId,
	file_name: missingFile.fileName,
	storage_path: missingFile.storagePath,
	expected_hash: missingFile.encryptedHash,
	actualHash: null,
	status: 'missing',
	size_bytes: missingFile.size,
	daysAgo: 45
});

const manifestPath = new URL('./demo-files-manifest.json', import.meta.url);
writeFileSync(manifestPath, JSON.stringify(manifest, null, 2));
const sqlPath = new URL('../supabase/seed/20261018_demo_files.sql', import.meta.url);
writeFileSync(sqlPath, buildSql(manifest));

if (process.env.DEMO_PUSH_MANIFEST === '1') {
	const response = await fetch(`${SUPABASE_URL}/rest/v1/_demo_seed_manifest`, {
		method: 'POST',
		headers: {
			apikey: SECRET_KEY,
			Authorization: `Bearer ${SECRET_KEY}`,
			'Content-Type': 'application/json',
			'Content-Profile': 'api',
			Prefer: 'resolution=merge-duplicates,return=minimal'
		},
		body: JSON.stringify({ id: 1, payload: manifest })
	});
	if (!response.ok) {
		const body = await response.text();
		throw new Error(`Manifest push failed (${response.status}): ${body.slice(0, 300)}`);
	}
	console.log('manifest pushed to api._demo_seed_manifest');
}
console.log(`manifest written: ${manifestPath.pathname}`);
console.log(`sql written: ${sqlPath.pathname}`);
console.log(
	`files: ${manifest.files.length}, deks: ${manifest.deks.length}, ledger: ${manifest.ledger.length}`
);
