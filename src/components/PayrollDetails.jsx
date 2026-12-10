import { useEffect, useMemo, useState } from 'react';
import Badge from './Badge';
import Metric from './Metric';
import { BTN, TH, TD, peso, signed, cx, INPUT } from '../lib/utils';
import { formatName, formatPayrollDateRange, formatPayrollStatus, roundHundredths, summarizeDisbursements } from '../lib/payrollApi';
import AidePayoutRow from './AidePayoutRow';

export default function PayrollDetails({
    payroll,
    disbursements = [],
    exclusions = [],
    exclusionsError = '',
    loading,
    loadingExclusions,
    deleting,
    working,
    actionError,
    onDeleteDraft,
    onReviewPayroll,
    onProcessAide,
    onProcessPayroll,
}) {
    const [verified, setVerified] = useState(false);
    const [expandedAide, setExpandedAide] = useState(null);
    const [processModal, setProcessModal] = useState(null); // { mode: 'payroll' | 'aide', aideId?, title, amount }
    const [refNumber, setRefNumber] = useState('');

    useEffect(() => {
        setVerified(false);
        setExpandedAide(null);
        setProcessModal(null);
        setRefNumber('');
    }, [payroll?.payroll_id, payroll?.payroll_status]);

    const aide_groups = useMemo(() => {
        const map = new Map();
        for (const d of disbursements) {
            const key = d.aide_id || 'unassigned';
            const gross = roundHundredths(d.aide_gross_payment);
            const rate = Number(d.commission_rate ?? 0.15);
            const commission = roundHundredths(gross * rate);
            const adjustment = roundHundredths(d.adjustment_fee);
            const grand_total = roundHundredths(d.grand_total);
            if (!map.has(key)) map.set(key, {
                key,
                aideId: d.aide_id,
                name: formatName(d.aide, d.aide_id),
                phone: d.aide?.phone_number || '',
                items: [],
                gross: 0,
                commission: 0,
                adjustment: 0,
                grand_total: 0,
                processed: 0,
                refs: new Set(),
            });
            const group = map.get(key);
            group.items.push({
                ...d,
                _gross: gross,
                _rate: rate,
                _commission: commission,
                _adjustment: adjustment,
                _grand_total: grand_total,
            });
            group.gross = roundHundredths(group.gross + gross);
            group.commission = roundHundredths(group.commission + commission);
            group.adjustment = roundHundredths(group.adjustment + adjustment);
            group.grand_total = roundHundredths(group.grand_total + grand_total);
            if (d.processed_date)
                group.processed++;
            if (d.payment_reference_number)
                group.refs.add(d.payment_reference_number);
        }
        return Array.from(map.values()).map((g) => ({
            ...g,
            complete: g.items.length > 0 && g.processed === g.items.length,
            refs: Array.from(g.refs),
        }));
    }, [disbursements]);

    if (!payroll) return (
        <div className='rounded-xl border border-dashed border-ink/15 bg-white p-8 text-center text-sm text-ink/50'>
            Select a payroll from the table above to see its breakdown and linked disbursements.
        </div>
    );

    const statusBadge = formatPayrollStatus(payroll.payroll_status);
    const rawStatus = String(payroll.payroll_status || '').trim().toLowerCase();
    const isDraft = rawStatus === 'draft';
    const isPending = rawStatus === 'pending' || rawStatus === 'reviewed';
    const isProcessed = rawStatus === 'processed';
    const hasAnyProcessed = disbursements.some((d) => Boolean(d.processed_date));
    const processedAidesCount = aide_groups.filter((g) => g.complete).length;    
    const canDeleteDraft = isDraft && !hasAnyProcessed;
    const totals = summarizeDisbursements(disbursements);
    const remainingNet = roundHundredths(disbursements
        .filter((d) => !d.processed_date)
        .reduce((s, d) => s + Number(d.grand_total || 0), 0)
    );
    const handleConfirmProcess = async (e) => {
        e.preventDefault();
        if (!processModal || working)
            return;
        const ok = processModal.mode === 'aide'
            ? await onProcessAide(payroll.payroll_id, processModal.aideId, refNumber)
            : await onProcessPayroll(payroll.payroll_id, refNumber);
        if (ok) {
            setProcessModal(null);
            setRefNumber('');
        }
    }
    return (
    <div className="space-y-4">
      <section className="space-y-4 rounded-xl border border-ink/10 bg-white p-5">
        {/* actions */}
        <div className="flex flex-wrap items-start justify-between gap-3 border-b border-ink/10 pb-4">
          <div>
            <div className="flex items-center gap-2.5">
              <h2 className="text-lg font-semibold text-ink">
                {payroll.payroll_code || 'Payroll'}
              </h2>
              <Badge value={statusBadge} />
            </div>
            <p className="mt-0.5 text-sm text-ink/60">
              Period: {formatPayrollDateRange(payroll.start_date, payroll.end_date)}
              {payroll.approver?.employee_name && (
                <> &bull; Reviewed by {payroll.approver.employee_name}</>
              )}
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2.5">
            {isDraft && (
              <>
                <label className="flex cursor-pointer items-center gap-2 text-sm text-ink/80">
                  <input
                    type="checkbox"
                    checked={verified}
                    disabled={disbursements.length === 0 || working}
                    onChange={(e) => setVerified(e.target.checked)}
                    className="size-4 accent-brand"
                  />
                  I checked the totals
                </label>

                <button
                  type="button"
                  className={BTN.primary}
                  disabled={!verified || disbursements.length === 0 || working}
                  onClick={() => onReviewPayroll(payroll.payroll_id, 'review')}
                  title={
                    disbursements.length === 0
                      ? 'Add eligible disbursements before reviewing'
                      : !verified
                        ? 'Confirm that you checked the totals first'
                        : 'Lock totals and move payroll to Reviewed'
                  }
                >
                  {working ? 'Saving...' : 'Mark as reviewed'}
                </button>

                <button
                  type="button"
                  className={BTN.ghost}
                  disabled={!canDeleteDraft || deleting || working}
                  onClick={() => onDeleteDraft(payroll.payroll_id)}
                  title={
                    canDeleteDraft
                      ? 'Delete this draft and release any linked disbursements back to the eligible pool'
                      : 'Cannot delete a draft once a payout has been processed'
                  }
                >
                  {deleting ? 'Deleting...' : 'Delete draft'}
                </button>
              </>
            )}

            {isPending && (
              <>
                <button
                  type="button"
                  className={BTN.ghost}
                  disabled={hasAnyProcessed || working}
                  onClick={() => onReviewPayroll(payroll.payroll_id, 'reopen')}
                  title={
                    hasAnyProcessed
                      ? 'Cannot return to draft once an aide payout has been processed'
                      : 'Reopen this payroll as Draft to make corrections'
                  }
                >
                  Return to draft
                </button>

                <button
                  type="button"
                  className={BTN.primary}
                  disabled={disbursements.length === 0 || working}
                  onClick={() => {
                    setRefNumber('');
                    setProcessModal({
                      mode: 'payroll',
                      title: `Process Payroll ${payroll.payroll_code || ''}`,
                      amount: remainingNet,
                    });
                  }}
                >
                  Process payroll
                </button>
              </>
            )}

            {isProcessed && (
              <span className="rounded-lg bg-emerald-50 px-3 py-1.5 text-xs font-medium text-emerald-800">
                Finalized &amp; locked
              </span>
            )}
          </div>
        </div>

        {actionError && (
          <p role="alert" className="rounded-lg bg-red-50 px-3 py-2 text-xs font-medium text-red-700">
            {actionError}
          </p>
        )}

        {/* Totals breakdown */}
        <div className="grid grid-cols-2 gap-3 lg:grid-cols-5">
          <Metric
            label="Gross services"
            value={peso(totals.gross)}
            hint={`${disbursements.length} booking${disbursements.length === 1 ? '' : 's'}`}
          />
          <Metric
            label="Commission"
            value={signed(-totals.commission)}
            hint="Summed per booking"
          />
          <Metric
            label="Adjustments"
            value={signed(totals.adjustment)}
            hint="Refunds & adjustments"
          />
          <Metric
            label="Net payout"
            value={peso(roundHundredths(payroll.total_payment))}
          />
          <Metric
            label={isProcessed ? 'Manongs paid' : 'Manongs in payroll'}
            value={payroll.aides_paid_count ?? 0}
            hint={`${processedAidesCount} of ${aide_groups.length} processed`}
          />
        </div>

        {/* Per-aide breakdown */}
        <div className="overflow-x-auto rounded-xl border border-ink/10">
          <table className="w-full text-sm">
            <thead className="border-b border-ink/10 bg-ink/[0.02]">
              <tr>
                <th className={TH}>Manong</th>
                <th className={TH}>Services</th>
                <th className={TH}>Gross</th>
                <th className={TH}>Commission</th>
                <th className={TH}>Adjustment</th>
                <th className={TH}>Final Payout</th>
                <th className={TH}>Payout</th>
                <th className={`${TH} text-right`}>Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-ink/10">
              {loading ? (
                <tr>
                  <td colSpan={8} className="px-4 py-6 text-center text-ink/50">
                    Loading disbursements...
                  </td>
                </tr>
              ) : aide_groups.length === 0 ? (
                <tr>
                  <td colSpan={8} className="px-4 py-6 text-center text-ink/50">
                    No disbursements linked to this payroll.
                  </td>
                </tr>
              ) : (
                aide_groups.map((group) => {
                  const isOpen = expandedAide === group.key;
                  const rowStatus = group.complete ? 'Processed' : 'Pending';
                  const canMarkAide = isPending && !group.complete && Boolean(group.aideId);

                  return (
                    <AidePayoutRow
                      key={group.key}
                      group={group}
                      open={isOpen}
                      status={rowStatus}
                      canMarkAide={canMarkAide}
                      working={working}
                      onToggle={() => setExpandedAide(isOpen ? null : group.key)}
                      onMarkProcessed={() => {
                        setRefNumber('');
                        setProcessModal({
                          mode: 'aide',
                          aideId: group.aideId,
                          title: `Mark ${group.name} as Processed`,
                          amount: group.grand_total,
                        });
                      }}
                    />
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </section>

      {/* Exclusions */}
      <section className="rounded-xl border border-ink/10 bg-white p-5">
        <div className="flex flex-wrap items-center justify-between gap-2">
          <div>
            <h3 className="text-sm font-semibold text-ink">Excluded from this run</h3>
            <p className="text-xs text-ink/60">
              Only completed, payable bookings without unresolved disputes or pending refunds appear in payroll.
            </p>
          </div>
          <span className="rounded-full bg-ink/5 px-2.5 py-0.5 text-xs font-medium text-ink/70">
            {exclusions.length} excluded
          </span>
        </div>

        {exclusionsError ? (
          <p className="mt-3 rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-800">
            {exclusionsError}
          </p>
        ) : loadingExclusions ? (
          <p className="mt-3 text-xs text-ink/50">Checking excluded bookings for this period...</p>
        ) : exclusions.length === 0 ? (
          <p className="mt-3 text-xs text-ink/50">
            No excluded bookings found within this payroll period.
          </p>
        ) : (
          <ul className="mt-3 divide-y divide-ink/5 text-sm">
            {exclusions.map((item) => (
              <li
                key={item.booking_id}
                className="flex flex-wrap items-center justify-between gap-2 py-2.5"
              >
                <div className="flex flex-wrap items-center gap-2">
                  <span className="font-mono text-xs font-semibold text-ink">
                    {item.booking_code}
                  </span>
                  <span className="text-xs text-ink/60">
                    {[item.aide_name || 'Unassigned', item.service_type].filter(Boolean).join(' · ')}
                  </span>
                  <span className="text-xs font-medium text-ink/70">
                    {peso(roundHundredths(item.amount))}
                  </span>
                </div>
                <span className="rounded-md bg-amber-50 px-2 py-0.5 text-xs font-medium text-amber-800">
                  {item.exclusion_remarks}
                </span>
              </li>
            ))}
          </ul>
        )}
      </section>

      {/* Modal (per-aide or full) */}
      {processModal && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-ink/40 p-4"
          onClick={() => !working && setProcessModal(null)}
        >
          <form
            onSubmit={handleConfirmProcess}
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-md space-y-4 rounded-xl border border-ink/10 bg-white p-5 shadow-2xl"
          >
            <div>
              <h3 className="text-base font-semibold text-ink">{processModal.title}</h3>
              <p className="mt-1 text-xs text-ink/60">
                {processModal.mode === 'aide'
                  ? `Marking this aide's payout (${peso(processModal.amount)}) as processed locks their bookings permanently so they can never re-enter a future payroll run.`
                  : `Processing this payroll locks all remaining payouts (${peso(processModal.amount)}) and finalizes the period.`}
              </p>
            </div>

            <div>
              <label className="block text-xs font-medium text-ink/70">
                Payout Reference Number (optional)
              </label>
              <input
                type="text"
                autoFocus
                placeholder="e.g. GCASH-PAY-2026-01 or CASH-VOUCHER-12"
                value={refNumber}
                onChange={(e) => setRefNumber(e.target.value)}
                className={cx(INPUT, 'mt-1')}
              />
            </div>

            <div className="flex justify-end gap-2">
              <button
                type="button"
                disabled={working}
                className={BTN.ghost}
                onClick={() => setProcessModal(null)}
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={working}
                className={BTN.primary}
              >
                {working ? 'Processing...' : 'Confirm Processed'}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}
