import { useCallback, useEffect, useMemo, useState } from 'react';
import Badge from './Badge';
import Metric from './Metric';
import { BTN, INPUT, TH, TD, cx, peso } from '../lib/utils';
import { roundHundredths } from '../lib/payrollApi';
import {
  cancelPendingRefund,
  fetchCurrentEmployee,
  fetchRefunds,
  formatRefundStatus,
  processRefund,
  reviewRefund,
} from '../lib/refundApi';

const STATUS_FILTERS = ['all', 'pending', 'approved', 'processed', 'rejected'];

export default function RefundsPanel({ onRefundProcessed }) {
  const [refunds, setRefunds] = useState([]);
  const [currentEmployee, setCurrentEmployee] = useState(null);
  const [statusFilter, setStatusFilter] = useState('all');

  const [loading, setLoading] = useState(true);
  const [busyId, setBusyId] = useState(null);
  const [error, setError] = useState('');

  // Process modal state
  const [processingTarget, setProcessingTarget] = useState(null);
  const [referenceNumber, setReferenceNumber] = useState('');

  const loadData = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const [rows, emp] = await Promise.all([
        fetchRefunds(),
        fetchCurrentEmployee(),
      ]);
      setRefunds(rows);
      setCurrentEmployee(emp);
    } catch (err) {
      setError(err.message || 'Failed to load refunds.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const role = String(currentEmployee?.employee_role || '').toLowerCase();
  const canApproveOrProcess = role === 'disbursement' || role === 'platform';

  const filtered = useMemo(() => {
    if (statusFilter === 'all') return refunds;
    return refunds.filter(
      (r) => String(r.refund_status).toLowerCase() === statusFilter
    );
  }, [refunds, statusFilter]);

  const kpis = useMemo(() => {
    let pendingCount = 0;
    let approvedCount = 0;
    let processedTotal = 0;
    for (const r of refunds) {
      const s = String(r.refund_status).toLowerCase();
      if (s === 'pending') pendingCount += 1;
      if (s === 'approved') approvedCount += 1;
      if (s === 'processed') {
        processedTotal = roundHundredths(processedTotal + Number(r.refund_amount || 0));
      }
    }
    return { pendingCount, approvedCount, processedTotal };
  }, [refunds]);

  const handleReview = async (refundId, decision) => {
    setBusyId(refundId);
    setError('');
    try {
      await reviewRefund(refundId, decision);
      await loadData();
    } catch (err) {
      setError(err.message);
    } finally {
      setBusyId(null);
    }
  };

  const handleCancel = async (refundId) => {
    setBusyId(refundId);
    setError('');
    try {
      await cancelPendingRefund(refundId);
      await loadData();
    } catch (err) {
      setError(err.message);
    } finally {
      setBusyId(null);
    }
  };

  const handleConfirmProcess = async (e) => {
    e.preventDefault();
    if (!processingTarget || !referenceNumber.trim()) return;
    setBusyId(processingTarget.refund_id);
    setError('');
    try {
      await processRefund(processingTarget.refund_id, referenceNumber);
      setProcessingTarget(null);
      setReferenceNumber('');
      await loadData();
      if (onRefundProcessed) await onRefundProcessed();
    } catch (err) {
      setError(err.message);
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="space-y-6">
      {/* Metrics */}
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-3">
        <Metric label="Pending Review" value={kpis.pendingCount} hint="Awaiting disbursement approval" />
        <Metric label="Approved" value={kpis.approvedCount} hint="Ready for payout reference" />
        <Metric label="Total Refunded" value={peso(kpis.processedTotal)} hint="Processed refunds" />
      </div>

      {error && (
        <p role="alert" className="rounded-lg bg-red-50 px-4 py-3 text-sm font-medium text-red-700">
          {error}
        </p>
      )}

      {/* Table */}
      <section className="rounded-xl border border-ink/10 bg-white">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-ink/10 px-4 py-3">
          <h2 className="text-sm font-semibold text-ink">Refund Requests</h2>
          <div className="flex flex-wrap gap-1.5">
            {STATUS_FILTERS.map((status) => (
              <button
                key={status}
                type="button"
                onClick={() => setStatusFilter(status)}
                className={cx(
                  'rounded-lg px-3 py-1 text-xs font-medium capitalize transition',
                  statusFilter === status
                    ? 'bg-ink text-cream'
                    : 'bg-ink/5 text-ink/70 hover:bg-ink/10'
                )}
              >
                {status}
              </button>
            ))}
          </div>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead className="border-b border-ink/10 bg-ink/[0.02]">
              <tr>
                <th className={TH}>Refund Code</th>
                <th className={TH}>Ticket / Booking</th>
                <th className={TH}>Type</th>
                <th className={TH}>Amount</th>
                <th className={TH}>Status</th>
                <th className={TH}>Audit / Ref</th>
                <th className={`${TH} text-right`}>Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-ink/10">
              {loading ? (
                <tr>
                  <td colSpan={7} className="px-4 py-6 text-center text-ink/50">
                    Loading refunds...
                  </td>
                </tr>
              ) : filtered.length === 0 ? (
                <tr>
                  <td colSpan={7} className="px-4 py-6 text-center text-ink/50">
                    No refunds found for this filter.
                  </td>
                </tr>
              ) : (
                filtered.map((r) => {
                  const status = String(r.refund_status).toLowerCase();
                  const isBusy = busyId === r.refund_id;
                  const deductsAide =
                    String(r.ticket?.action_needed || '').toLowerCase() ===
                    'refund_resident_deduct_aide';
                  const canCancel =
                    status === 'pending' &&
                    (canApproveOrProcess || r.requested_by === currentEmployee?.employee_id);

                  return (
                    <tr key={r.refund_id} className="hover:bg-ink/[0.02]">
                      <td className={`${TD} font-mono text-xs font-semibold`}>
                        {r.refund_code}
                      </td>
                      <td className={TD}>
                        <div className="font-mono text-xs font-medium">
                          {r.ticket?.ticket_code || 'Direct'}
                        </div>
                        <div className="text-xs text-ink/50">
                          {r.booking?.booking_code || r.booking_id?.slice(0, 8)}
                        </div>
                      </td>
                      <td className={TD}>
                        <span className="text-xs text-ink/80">
                          {deductsAide ? 'Deduct Aide' : 'Condo Only'}
                        </span>
                      </td>
                      <td className={`${TD} font-semibold`}>
                        {peso(roundHundredths(r.refund_amount))}
                        {r.payment && (
                          <div className="text-xs font-normal text-ink/50">
                            of {peso(r.payment.amount)} ({r.payment.payment_method})
                          </div>
                        )}
                      </td>
                      <td className={TD}>
                        <Badge value={formatRefundStatus(r.refund_status)} />
                      </td>
                      <td className={`${TD} text-xs text-ink/60`}>
                        <div>Req: {r.requester?.employee_name || '-'}</div>
                        {r.refund_reference_number && (
                          <div className="font-mono text-ink">
                            Ref: {r.refund_reference_number}
                          </div>
                        )}
                      </td>
                      <td className={`${TD} text-right`}>
                        <div className="flex justify-end gap-1.5">
                          {status === 'pending' && canApproveOrProcess && (
                            <>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => handleReview(r.refund_id, 'approved')}
                                className={BTN.primary}
                              >
                                Approve
                              </button>
                              <button
                                type="button"
                                disabled={isBusy}
                                onClick={() => handleReview(r.refund_id, 'rejected')}
                                className={BTN.ghost}
                              >
                                Reject
                              </button>
                            </>
                          )}
                          {canCancel && (
                            <button
                              type="button"
                              disabled={isBusy}
                              onClick={() => handleCancel(r.refund_id)}
                              className={BTN.ghost}
                            >
                              Cancel
                            </button>
                          )}
                          {status === 'approved' && canApproveOrProcess && (
                            <button
                              type="button"
                              disabled={isBusy}
                              onClick={() => {
                                setProcessingTarget(r);
                                setReferenceNumber('');
                                setError('');
                              }}
                              className={BTN.dark}
                            >
                              Process
                            </button>
                          )}
                          {status === 'processed' && (
                            <span className="text-xs text-ink/50">Completed</span>
                          )}
                          {status === 'rejected' && (
                            <span className="text-xs text-ink/50">Closed</span>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </section>

      {/* Process Refund Modal */}
      {processingTarget && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-ink/40 p-4"
          onClick={() => setProcessingTarget(null)}
        >
          <form
            onSubmit={handleConfirmProcess}
            onClick={(e) => e.stopPropagation()}
            className="w-full max-w-md rounded-xl border border-ink/10 bg-white p-5 shadow-2xl space-y-4"
          >
            <div>
              <h3 className="text-base font-semibold text-ink">
                Process Refund {processingTarget.refund_code}
              </h3>
              <p className="mt-1 text-xs text-ink/60">
                Confirming will disburse {peso(processingTarget.refund_amount)}, update the resident&apos;s payment status, and apply any linked aide adjustment.
              </p>
            </div>

            <div>
              <label className="block text-xs font-medium text-ink/70">
                Refund Reference Number (GCash / Bank / Cash Voucher)
              </label>
              <input
                type="text"
                required
                autoFocus
                placeholder="e.g. GCASH-9920184 or CV-2026-041"
                value={referenceNumber}
                onChange={(e) => setReferenceNumber(e.target.value)}
                className={cx(INPUT, 'mt-1')}
              />
            </div>

            <div className="flex justify-end gap-2">
              <button
                type="button"
                className={BTN.ghost}
                onClick={() => setProcessingTarget(null)}
              >
                Cancel
              </button>
              <button
                type="submit"
                disabled={!referenceNumber.trim() || busyId === processingTarget.refund_id}
                className={BTN.primary}
              >
                {busyId === processingTarget.refund_id ? 'Processing...' : 'Confirm Refund'}
              </button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
}