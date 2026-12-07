import { useCallback, useEffect, useState } from 'react';
import Badge from './Badge';
import { BTN, INPUT, cx, peso } from '../lib/utils';
import {
  fetchBookingRefundContext,
  formatRefundStatus,
  requestRefund,
} from '../lib/refundApi';

const REFUND_ACTIONS = new Set([
  'refund_resident_deduct_aide',
  'refund_resident_only',
]);

export default function TicketRefundBox({ caseSelected, isActionDirty }) {
  const normalizedAction = String(caseSelected.actionCode || 'none').toLowerCase();
  const isRefundAction = REFUND_ACTIONS.has(normalizedAction);

  const [loading, setLoading] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  const [payments, setPayments] = useState([]);
  const [refunds, setRefunds] = useState([]);

  const [selectedPaymentId, setSelectedPaymentId] = useState('');
  const [amount, setAmount] = useState('');
  const [reason, setReason] = useState('');

  const loadContext = useCallback(async () => {
    if (!isRefundAction || !caseSelected.bookingId) return;
    setLoading(true);
    setError('');
    try {
      const ctx = await fetchBookingRefundContext(caseSelected.bookingId);
      setPayments(ctx.payments);
      setRefunds(ctx.refunds);

      const firstEligible = ctx.payments.find((p) => p.remaining_refundable > 0);
      if (firstEligible) {
        setSelectedPaymentId(firstEligible.payment_id);
        const suggested = Number(caseSelected.actionAmount || 0);
        const initialAmount =
          suggested > 0
            ? Math.min(suggested, firstEligible.remaining_refundable)
            : firstEligible.remaining_refundable;
        setAmount(initialAmount.toFixed(2));
      } else {
        setSelectedPaymentId('');
        setAmount('');
      }
    } catch (err) {
      setError(err.message || 'Could not load booking payment details.');
    } finally {
      setLoading(false);
    }
  }, [isRefundAction, caseSelected.bookingId, caseSelected.actionAmount]);

  useEffect(() => {
    loadContext();
  }, [loadContext]);

  if (!isRefundAction) return null;

  const existingTicketRefund = refunds.find(
    (r) => r.ticket_id === caseSelected.id
  );
  const selectedPayment = payments.find(
    (p) => p.payment_id === selectedPaymentId
  );

  const handleSubmit = async (e) => {
    e.preventDefault();
    if (!selectedPaymentId || !amount || submitting) return;
    setSubmitting(true);
    setError('');
    try {
      await requestRefund({
        paymentId: selectedPaymentId,
        refundAmount: Number(amount),
        refundReason: reason || caseSelected.resolution || caseSelected.description || '',
        ticketId: caseSelected.id,
      });
      setReason('');
      await loadContext();
    } catch (err) {
      setError(err.message || 'Failed to request refund.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <section className="rounded-xl border border-ink/10 bg-cream/40 p-3.5 space-y-3">
      <div className="flex items-center justify-between gap-2">
        <h3 className="text-sm font-semibold text-ink">Refund Request</h3>
        <span className="text-xs text-ink/60">
          {normalizedAction === 'refund_resident_deduct_aide'
            ? 'Deducts from aide payout'
            : 'Condominium absorbs refund'}
        </span>
      </div>

      {isActionDirty && (
        <p className="rounded-lg bg-amber-50 px-3 py-2 text-xs text-amber-800">
          Click <strong>Save action</strong> above before submitting a refund request.
        </p>
      )}

      {error && (
        <p role="alert" className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-xs text-red-700">
          {error}
        </p>
      )}

      {!caseSelected.bookingId ? (
        <p className="text-xs text-ink/60">
          This ticket has no linked booking ID, so a payment refund cannot be created from here.
        </p>
      ) : loading ? (
        <p className="text-xs text-ink/50">Checking payment and refund status...</p>
      ) : existingTicketRefund ? (
        <div className="rounded-lg border border-ink/10 bg-white p-3 text-xs space-y-1.5">
          <div className="flex items-center justify-between gap-2">
            <span className="font-mono font-semibold text-ink">
              {existingTicketRefund.refund_code}
            </span>
            <Badge value={formatRefundStatus(existingTicketRefund.refund_status)} />
          </div>
          <div className="flex justify-between text-ink/70">
            <span>Refund amount</span>
            <span className="font-semibold text-ink">
              {peso(existingTicketRefund.refund_amount)}
            </span>
          </div>
          {existingTicketRefund.refund_reference_number && (
            <div className="flex justify-between text-ink/70">
              <span>Reference #</span>
              <span className="font-mono text-ink">
                {existingTicketRefund.refund_reference_number}
              </span>
            </div>
          )}
        </div>
      ) : payments.length === 0 ? (
        <p className="text-xs text-ink/60">
          No paid or partially refunded payment found for this booking.
        </p>
      ) : (
        <form onSubmit={handleSubmit} className="space-y-2.5">
          <div>
            <label className="block text-xs font-medium text-ink/70">
              Payment to refund
            </label>
            <select
              className={cx(INPUT, 'mt-1')}
              value={selectedPaymentId}
              disabled={submitting || isActionDirty}
              onChange={(e) => {
                const nextId = e.target.value;
                setSelectedPaymentId(nextId);
                const nextPay = payments.find((p) => p.payment_id === nextId);
                if (nextPay) setAmount(nextPay.remaining_refundable.toFixed(2));
              }}
            >
              {payments.map((p) => (
                <option
                  key={p.payment_id}
                  value={p.payment_id}
                  disabled={p.remaining_refundable <= 0}
                >
                  {String(p.payment_method).toUpperCase()} — Paid {peso(p.amount)} (Remaining {peso(p.remaining_refundable)})
                </option>
              ))}
            </select>
          </div>

          <div>
            <label className="block text-xs font-medium text-ink/70">
              Refund amount (PHP)
            </label>
            <input
              type="number"
              min="0.01"
              max={selectedPayment?.remaining_refundable ?? undefined}
              step="0.01"
              required
              disabled={submitting || isActionDirty || !selectedPayment}
              value={amount}
              onChange={(e) => setAmount(e.target.value)}
              className={cx(INPUT, 'mt-1')}
            />
          </div>

          <div>
            <label className="block text-xs font-medium text-ink/70">
              Refund reason
            </label>
            <input
              type="text"
              placeholder="Brief reason for disbursement review"
              disabled={submitting || isActionDirty}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              className={cx(INPUT, 'mt-1')}
            />
          </div>

          <button
            type="submit"
            disabled={submitting || isActionDirty || !selectedPayment || Number(amount) <= 0}
            className={cx(BTN.primary, 'w-full')}
          >
            {submitting ? 'Submitting request...' : 'Request Refund'}
          </button>
        </form>
      )}
    </section>
  );
}