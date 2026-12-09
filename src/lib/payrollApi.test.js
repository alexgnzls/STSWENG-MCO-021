/*
    Unit tests for the D13-D15 payroll helpers in payrollApi.js.
    The Supabase client is replaced with a fake, so these run without a backend.
    The eligibility rules themselves live in the database functions and are covered
    by the Robot suites in tests/e2e/suites (D13-D15).
*/
import { describe, it, expect, vi, beforeEach } from 'vitest';

const { rpc } = vi.hoisted(() => ({ rpc: vi.fn() }));
vi.mock('./supabase', () => ({ supabase: { rpc } }));

import {
  summarizeDisbursements,
  roundHundredths,
  formatPayrollStatus,
  formatName,
  formatPayrollDateRange,
  fetchPayrollExclusions,
  reviewPayroll,
  processAidePayout,
  processPayroll,
} from './payrollApi.js';

beforeEach(() => {
  rpc.mockReset();
});

describe('D14 payroll totals (summarizeDisbursements)', () => {
  it('adds up gross, commission, adjustments and net payout across bookings', () => {
    const totals = summarizeDisbursements([
      { aide_gross_payment: 1000, commission_rate: 0.15, adjustment_fee: 0, grand_total: 850 },
      { aide_gross_payment: 500, commission_rate: 0.15, adjustment_fee: -100, grand_total: 325 },
    ]);
    expect(totals).toEqual({ gross: 1500, commission: 225, adjustment: -100, netPayout: 1175 });
    expect(roundHundredths(totals.gross - totals.commission + totals.adjustment)).toBe(totals.netPayout);
  });

  it('uses a 15% commission when a booking has no rate', () => {
    const totals = summarizeDisbursements([
      { aide_gross_payment: 200, commission_rate: null, adjustment_fee: 0, grand_total: 170 },
      { aide_gross_payment: 100, adjustment_fee: 0, grand_total: 85 },
    ]);
    expect(totals.commission).toBe(45);
  });

  it('keeps a 0% commission rate instead of replacing it with 15%', () => {
    const totals = summarizeDisbursements([
      { aide_gross_payment: 400, commission_rate: 0, adjustment_fee: 0, grand_total: 400 },
    ]);
    expect(totals.commission).toBe(0);
  });

  it('rounds each booking to the centavo before adding them up', () => {
    // 15% of 10.10 is 1.515, which rounds to 1.52 per booking (4.56 for three),
    // while rounding the 30.30 total once would give 4.55.
    const booking = { aide_gross_payment: 10.1, commission_rate: 0.15, adjustment_fee: 0, grand_total: 8.58 };
    const totals = summarizeDisbursements([booking, booking, booking]);
    expect(totals.commission).toBe(4.56);
    expect(totals.netPayout).toBe(25.74);
    expect(roundHundredths(totals.gross - totals.commission + totals.adjustment)).toBe(totals.netPayout);
  });

  it('accepts amounts that arrive as numeric strings', () => {
    const totals = summarizeDisbursements([
      { aide_gross_payment: '1000.00', commission_rate: '0.15', adjustment_fee: '-50.00', grand_total: '800.00' },
    ]);
    expect(totals).toEqual({ gross: 1000, commission: 150, adjustment: -50, netPayout: 800 });
  });

  it('returns zeros for a payroll with no bookings', () => {
    const zero = { gross: 0, commission: 0, adjustment: 0, netPayout: 0 };
    expect(summarizeDisbursements([])).toEqual(zero);
    expect(summarizeDisbursements()).toEqual(zero);
  });
});

describe('D14 centavo rounding (roundHundredths)', () => {
  it('rounds to the nearest centavo without floating-point drift', () => {
    expect(roundHundredths(0.1 + 0.2)).toBe(0.3);
    expect(roundHundredths(1.005)).toBe(1.01);
    expect(roundHundredths(49.9995)).toBe(50);
  });

  it('treats missing amounts as zero', () => {
    expect(roundHundredths(null)).toBe(0);
    expect(roundHundredths(undefined)).toBe(0);
    expect(roundHundredths('')).toBe(0);
  });
});

describe('D14 payroll status labels (formatPayrollStatus)', () => {
  it('shows the stored statuses with their screen labels', () => {
    expect(formatPayrollStatus('draft')).toBe('Draft');
    expect(formatPayrollStatus('pending')).toBe('Reviewed');
    expect(formatPayrollStatus('processed')).toBe('Processed');
  });

  it('ignores letter case', () => {
    expect(formatPayrollStatus('PENDING')).toBe('Reviewed');
    expect(formatPayrollStatus('Processed')).toBe('Processed');
  });

  it('falls back to Draft when there is no status and keeps unknown statuses as they are', () => {
    expect(formatPayrollStatus(null)).toBe('Draft');
    expect(formatPayrollStatus('')).toBe('Draft');
    expect(formatPayrollStatus('on_hold')).toBe('on_hold');
  });
});

describe('D15 Manong names on payout rows (formatName)', () => {
  it('joins the name parts and skips blank ones', () => {
    expect(formatName({ first_name: 'Juan', middle_name: '', last_name: 'Dela Cruz', suffix: 'Jr.' }))
      .toBe('Juan Dela Cruz Jr.');
    expect(formatName({ first_name: ' Ana ', middle_name: null, last_name: ' Reyes ' })).toBe('Ana Reyes');
  });

  it('shows a shortened ID when the Manong record is missing or has no name', () => {
    expect(formatName(null, 'a1b2c3d4-e5f6-7890')).toBe('a1b2c3d4...');
    expect(formatName({ first_name: '', last_name: '  ' }, 'a1b2c3d4-e5f6-7890')).toBe('a1b2c3d4...');
  });

  it('falls back to "Manong" when there is no record and no ID', () => {
    expect(formatName(null)).toBe('Manong');
    expect(formatName({ first_name: '' })).toBe('Manong');
  });
});

describe('D14 payroll period label (formatPayrollDateRange)', () => {
  it('formats both ends of the period', () => {
    expect(formatPayrollDateRange('2026-11-16', '2026-11-30')).toBe('Nov 16, 2026 - Nov 30, 2026');
  });

  it('shows a dash when either date is missing', () => {
    expect(formatPayrollDateRange(null, '2026-11-30')).toBe('-');
    expect(formatPayrollDateRange('2026-11-16', '')).toBe('-');
  });
});

describe('D13 excluded bookings (fetchPayrollExclusions)', () => {
  it('asks the server for the payroll\'s excluded bookings in Manila time', async () => {
    const rows = [{ booking_id: 'b-1', booking_code: 'BK-1', exclusion_remarks: 'Booking cancelled' }];
    rpc.mockResolvedValue({ data: rows, error: null });
    await expect(fetchPayrollExclusions('pr-1')).resolves.toEqual(rows);
    expect(rpc).toHaveBeenCalledWith('adm_get_payroll_exclusions', {
      param_payroll_id: 'pr-1',
      param_timezone: 'Asia/Manila',
    });
  });

  it('returns an empty list when the server sends nothing back', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await expect(fetchPayrollExclusions('pr-1')).resolves.toEqual([]);
  });

  it('shows the server\'s error message, or a default one', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'permission denied' } });
    await expect(fetchPayrollExclusions('pr-1')).rejects.toThrow('permission denied');
    rpc.mockResolvedValueOnce({ data: null, error: {} });
    await expect(fetchPayrollExclusions('pr-1')).rejects.toThrow('Failed to load excluded bookings.');
  });
});

describe('D14 review and reopen (reviewPayroll)', () => {
  it('marks the payroll as reviewed by default', async () => {
    rpc.mockResolvedValue({ data: { payroll_status: 'pending' }, error: null });
    await expect(reviewPayroll('pr-1')).resolves.toEqual({ payroll_status: 'pending' });
    expect(rpc).toHaveBeenCalledWith('adm_review_payroll', { param_payroll_id: 'pr-1', param_action: 'review' });
  });

  it('sends "reopen" when returning the payroll to draft', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await reviewPayroll('pr-1', 'reopen');
    expect(rpc).toHaveBeenCalledWith('adm_review_payroll', { param_payroll_id: 'pr-1', param_action: 'reopen' });
  });

  it('shows the server\'s refusal, or a default message', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'adm_review_payroll: payroll contains no disbursements' } });
    await expect(reviewPayroll('pr-1')).rejects.toThrow('adm_review_payroll: payroll contains no disbursements');
    rpc.mockResolvedValueOnce({ data: null, error: {} });
    await expect(reviewPayroll('pr-1')).rejects.toThrow('Failed to update payroll review status.');
  });
});

describe('D15 mark one Manong\'s payout processed (processAidePayout)', () => {
  it('sends the payroll, the Manong and the trimmed reference number', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await processAidePayout('pr-1', 'aide-1', '  GCASH-PAY-2026-01  ');
    expect(rpc).toHaveBeenCalledWith('adm_process_aide_payout', {
      param_payroll_id: 'pr-1',
      param_aide_id: 'aide-1',
      param_reference_number: 'GCASH-PAY-2026-01',
    });
  });

  it('sends no reference number when the field is left blank', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await processAidePayout('pr-1', 'aide-1', '   ');
    await processAidePayout('pr-1', 'aide-1');
    for (const [, params] of rpc.mock.calls) {
      expect(params.param_reference_number).toBeNull();
    }
  });

  it('shows the server\'s refusal, or a default message', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'adm_process_aide_payout: aide has no pending disbursements' } });
    await expect(processAidePayout('pr-1', 'aide-1', '')).rejects.toThrow('adm_process_aide_payout: aide has no pending disbursements');
    rpc.mockResolvedValueOnce({ data: null, error: {} });
    await expect(processAidePayout('pr-1', 'aide-1', '')).rejects.toThrow('Failed to mark aide payout as processed.');
  });
});

describe('D14/D15 process the whole payroll (processPayroll)', () => {
  it('sends the payroll and the trimmed reference number', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await processPayroll('pr-1', ' CASH-VOUCHER-12 ');
    expect(rpc).toHaveBeenCalledWith('adm_process_payroll', {
      param_payroll_id: 'pr-1',
      param_reference_number: 'CASH-VOUCHER-12',
    });
  });

  it('sends no reference number when the field is left blank', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    await processPayroll('pr-1', '');
    expect(rpc).toHaveBeenCalledWith('adm_process_payroll', {
      param_payroll_id: 'pr-1',
      param_reference_number: null,
    });
  });

  it('shows the server\'s refusal, or a default message', async () => {
    rpc.mockResolvedValueOnce({ data: null, error: { message: 'adm_process_payroll: cannot mark pending payroll as processed' } });
    await expect(processPayroll('pr-1')).rejects.toThrow('adm_process_payroll: cannot mark pending payroll as processed');
    rpc.mockResolvedValueOnce({ data: null, error: {} });
    await expect(processPayroll('pr-1')).rejects.toThrow('Failed to process payroll.');
  });
});
