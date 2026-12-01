// Free trial / "activate with mobile number" on the licence screen. The Main PC's server asks the online
// licence server (OTP by email first) and saves the key it gets back.
import { type CSSProperties, useState } from 'react';
import { getErrorMessage } from '../../services/api/httpClient';
import { activateOnline, requestLicenceOtp, startTrial } from '../../services/api/licenseApi';

type Mode = 'trial' | 'mobile';

const label: CSSProperties = {
  fontSize: '0.78em', fontWeight: 600, color: '#64748b', textTransform: 'uppercase',
  letterSpacing: '0.5px', marginBottom: 6, display: 'block',
};
const input: CSSProperties = {
  width: '100%', padding: '11px 14px', border: '1px solid #e2e8f0', borderRadius: 10, fontSize: '0.95em',
  outline: 'none', boxSizing: 'border-box', color: '#1e293b',
};

export function OnlineActivation({ mode, onActivated }: { mode: Mode; onActivated: () => void }) {
  const [mobile, setMobile] = useState('');
  const [shopName, setShopName] = useState('');
  const [email, setEmail] = useState('');
  const [sentTo, setSentTo] = useState('');
  const [otp, setOtp] = useState('');
  const [otpSent, setOtpSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  const mobileOk = /^[6-9]\d{9}$/.test(mobile.replace(/\D/g, '').slice(-10));
  const emailOk = /^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$/.test(email.trim());
  // A trial is a new shop: the OTP goes to the email typed here. A bought licence: to the email on record.
  const canSend = mobileOk && (mode === 'mobile' || (shopName.trim() !== '' && emailOk)) && !busy;
  const canSubmit = otpSent && /^\d{6}$/.test(otp) && !busy;

  async function run(action: () => Promise<unknown>) {
    setBusy(true);
    setError('');
    try {
      await action();
    } catch (err) {
      setError(getErrorMessage(err));
    } finally {
      setBusy(false);
    }
  }

  const sendOtp = () => run(async () => {
    setSentTo(await requestLicenceOtp(mobile, email.trim()));
    setOtpSent(true);
  });

  const submit = () => run(async () => {
    const status = mode === 'trial' ? await startTrial(mobile, otp, shopName.trim()) : await activateOnline(mobile, otp);
    if (status.valid) onActivated();
    else setError('The licence could not be activated on this PC. Please call support.');
  });

  const button = (enabled: boolean): CSSProperties => ({
    width: '100%', padding: '12px', borderRadius: 10, border: 'none', fontWeight: 700, fontSize: '0.98em',
    background: enabled ? 'linear-gradient(135deg, #4f46e5, #7c3aed)' : '#e2e8f0',
    color: enabled ? '#fff' : '#94a3b8', cursor: enabled ? 'pointer' : 'not-allowed',
  });

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
      <div style={{ fontSize: '0.85em', color: '#475569' }}>
        {mode === 'trial'
          ? 'Try every feature free for 7 days. One trial per shop. The OTP comes by email. This PC needs internet once.'
          : 'Bought LiteRetail? Enter the mobile number you bought it with. The OTP goes to your registered email.'}
      </div>
      {mode === 'trial' && (
        <label>
          <span style={label}>Shop name</span>
          <input style={input} value={shopName} maxLength={200} disabled={otpSent}
            onChange={(e) => setShopName(e.target.value)} placeholder="e.g. Shree Supermarket" />
        </label>
      )}
      <label>
        <span style={label}>Mobile number</span>
        <input style={input} value={mobile} inputMode="numeric" maxLength={14} disabled={otpSent}
          onChange={(e) => setMobile(e.target.value)} placeholder="10-digit mobile" />
      </label>
      {mode === 'trial' && (
        <label>
          <span style={label}>Email (the OTP is sent here)</span>
          <input style={input} type="email" value={email} maxLength={200} disabled={otpSent}
            onChange={(e) => setEmail(e.target.value)} placeholder="shop@gmail.com" />
        </label>
      )}
      {otpSent && (
        <label>
          <span style={label}>OTP sent to {sentTo || 'your email'}</span>
          <input style={{ ...input, letterSpacing: '4px', fontFamily: 'monospace' }} value={otp} inputMode="numeric"
            maxLength={6} autoFocus onChange={(e) => setOtp(e.target.value.replace(/\D/g, ''))} placeholder="6 digits" />
        </label>
      )}
      {error && <div style={{ fontSize: '0.82em', color: '#dc2626' }}>⚠ {error}</div>}
      {otpSent ? (
        <>
          <button type="button" style={button(canSubmit)} disabled={!canSubmit} onClick={submit}>
            {busy ? 'Please wait…' : mode === 'trial' ? 'Start free trial' : 'Activate'}
          </button>
          <button type="button" disabled={busy} onClick={() => { setOtpSent(false); setOtp(''); setError(''); }}
            style={{ background: 'none', border: 'none', color: '#4f46e5', cursor: 'pointer', fontSize: '0.85em' }}>
            Change number / send the OTP again
          </button>
        </>
      ) : (
        <button type="button" style={button(canSend)} disabled={!canSend} onClick={sendOtp}>
          {busy ? 'Sending…' : 'Send OTP'}
        </button>
      )}
    </div>
  );
}
