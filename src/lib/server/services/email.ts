import { env } from '$env/dynamic/private';
import { Resend } from 'resend';

/**
 * Transactional email service backed by Resend.
 *
 * SERVER-ONLY: never import from client-side code. Configuration lives in
 * `RESEND_API_KEY` (required, the sender silently disables without it) and
 * `RESEND_FROM_EMAIL` (optional; falls back to the Resend sandbox sender,
 * which only delivers to the Resend account owner's address).
 */

export type EmailResult = { success: true } | { success: false; error: string };

const DEFAULT_FROM = 'DMVault <onboarding@resend.dev>';

/** Escapes HTML-significant characters in interpolated email values. */
function escapeHtml(value: string): string {
	return value
		.replace(/&/g, '&amp;')
		.replace(/</g, '&lt;')
		.replace(/>/g, '&gt;')
		.replace(/"/g, '&quot;');
}

function buildResetPasswordHtml(recipientName: string, resetLink: string): string {
	const name = escapeHtml(recipientName);
	const link = escapeHtml(resetLink);
	return `<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8" /><meta name="viewport" content="width=device-width, initial-scale=1" /></head>
<body style="margin:0;padding:0;background-color:#f4f4f5;font-family:Arial,Helvetica,sans-serif;">
  <div style="max-width:560px;margin:0 auto;padding:32px 16px;">
    <div style="background-color:#09090b;border-radius:12px 12px 0 0;padding:24px 32px;">
      <span style="color:#fafafa;font-size:18px;font-weight:700;letter-spacing:0.08em;">DMVAULT</span>
    </div>
    <div style="background-color:#ffffff;border:1px solid #e4e4e7;border-top:none;border-radius:0 0 12px 12px;padding:32px;">
      <h1 style="margin:0 0 16px;font-size:20px;font-weight:700;color:#18181b;">Password reset requested</h1>
      <p style="margin:0 0 16px;font-size:14px;line-height:1.6;color:#3f3f46;">Hi ${name},</p>
      <p style="margin:0 0 24px;font-size:14px;line-height:1.6;color:#3f3f46;">
        An administrator has reset the password for your DMVault account. Use the button below to
        choose a new password. The link is <strong>single-use</strong> and <strong>time-limited</strong>.
      </p>
      <p style="margin:0 0 24px;text-align:center;">
        <a href="${link}" style="display:inline-block;background-color:#09090b;color:#fafafa;font-size:14px;font-weight:600;text-decoration:none;padding:12px 28px;border-radius:8px;">Reset your password</a>
      </p>
      <p style="margin:0 0 16px;font-size:13px;line-height:1.6;color:#52525b;">
        If the button does not work, copy and paste this link into your browser:<br />
        <a href="${link}" style="color:#2563eb;word-break:break-all;">${link}</a>
      </p>
      <div style="margin:0 0 16px;padding:12px 16px;background-color:#fffbeb;border:1px solid #fde68a;border-radius:8px;">
        <p style="margin:0;font-size:13px;line-height:1.6;color:#92400e;">
          <strong>Encrypted files:</strong> your encrypted files stay accessible only if you confirm
          your recovery key during the reset. Without it, fresh encryption keys are generated and old
          files can no longer be decrypted.
        </p>
      </div>
      <p style="margin:0;font-size:13px;line-height:1.6;color:#71717a;">
        If you did not expect this reset, contact your system administrator immediately.
      </p>
    </div>
    <p style="margin:16px 0 0;font-size:12px;color:#a1a1aa;text-align:center;">
      This is an automated message from DMVault. Please do not reply.
    </p>
  </div>
</body>
</html>`;
}

function buildResetPasswordText(recipientName: string, resetLink: string): string {
	return `Hi ${recipientName},

An administrator has reset the password for your DMVault account. Open the link below to choose a new password. The link is single-use and time-limited.

${resetLink}

Encrypted files: your encrypted files stay accessible only if you confirm your recovery key during the reset. Without it, fresh encryption keys are generated and old files can no longer be decrypted.

If you did not expect this reset, contact your system administrator immediately.

- DMVault (automated message, do not reply)`;
}

/**
 * Sends a transactional email through Resend. When `to` is omitted the message
 * is addressed to the sender itself — pair it with `bcc` for one-to-many
 * digests that keep recipient addresses private in a single Resend API call
 * (e.g. the weekly deadline digest).
 *
 * Fails closed: any provider/configuration problem returns success: false so
 * the caller surfaces the error instead of implying the email went out.
 */
export async function sendEmail(params: {
	to?: string;
	bcc?: string[];
	subject: string;
	html: string;
	text: string;
}): Promise<EmailResult> {
	const apiKey = env.RESEND_API_KEY;
	if (!apiKey) {
		console.error('Email aborted: RESEND_API_KEY is not configured.');
		return { success: false, error: 'The email service is not configured on the server.' };
	}

	const from = env.RESEND_FROM_EMAIL ?? DEFAULT_FROM;
	const resend = new Resend(apiKey);
	const { error } = await resend.emails.send({
		from,
		to: params.to ?? from,
		bcc: params.bcc,
		subject: params.subject,
		html: params.html,
		text: params.text
	});

	if (error) {
		console.error('Resend email error:', error);
		return { success: false, error: error.message ?? 'The email provider rejected the request.' };
	}
	return { success: true };
}

/**
 * Emails an admin-generated password recovery link to the target user.
 */
export async function sendPasswordResetEmail(params: {
	to: string;
	recipientName: string;
	resetLink: string;
}): Promise<EmailResult> {
	return sendEmail({
		to: params.to,
		subject: 'Reset your DMVault password',
		html: buildResetPasswordHtml(params.recipientName, params.resetLink),
		text: buildResetPasswordText(params.recipientName, params.resetLink)
	});
}
