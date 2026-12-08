import { supabase } from './supabase';

const REFUND_STATUS_LABELS = {
  pending: 'Pending',
  approved: 'Approved',
  processed: 'Processed',
  rejected: 'Rejected',
};

export const formatRefundStatus = (status) =>
  REFUND_STATUS_LABELS[String(status || '').toLowerCase()] || status || 'Pending';

export async function fetchCurrentEmployee() {
  const {
    data: { user },
    error: authError,
  } = await supabase.auth.getUser();
  if (authError || !user) throw new Error('Your session expired. Please sign in again.');

  const { data, error } = await supabase
    .from('adm_employees')
    .select('employee_id, employee_name, employee_role')
    .eq('employee_id', user.id)
    .is('deletion_date', null)
    .single();

  if (error) throw error;
  return data;
}

function mapRefundError(error, fallback) {
  if (!error) return new Error(fallback);
  if (error.code === '23505') {
    return new Error('An active refund already exists for this ticket and payment.');
  }
  if (error.code === '42501') {
    return new Error('You do not have permission to perform this refund action.');
  }
  return new Error(error.message || fallback);
}

export async function fetchRefunds({ status = 'all' } = {}) {
  let query = supabase
    .from('adm_refunds')
    .select(`
      refund_id,
      refund_code,
      refund_status,
      refund_amount,
      refund_reason,
      refund_reference_number,
      ticket_id,
      booking_id,
      payment_id,
      resident_id,
      requested_by,
      approved_by,
      processed_by,
      approval_date,
      processed_date,
      creation_date,
      booking:usr_bookings (
        booking_id,
        booking_code,
        service_type
      ),
      ticket:adm_tickets (
        ticket_code,
        ticket_status,
        action_needed,
        action_amount,
        is_implemented
      ),
      payment:usr_payments (
        amount,
        payment_method,
        payment_status,
        reference_number
      ),
      requester:adm_employees!adm_refunds_requested_by_fkey ( employee_name ),
      approver:adm_employees!adm_refunds_approved_by_fkey ( employee_name ),
      processor:adm_employees!adm_refunds_processed_by_fkey ( employee_name )
    `)
    .is('deletion_date', null)
    .order('creation_date', { ascending: false });

  if (status && status !== 'all') {
    query = query.eq('refund_status', status);
  }
  const { data, error } = await query;
  if (error) throw mapRefundError(error, 'Failed to load refunds.');
  return data ?? [];
}

export async function fetchBookingRefundContext(bookingId) {
  const [paymentsRes, refundsRes] = await Promise.all([
    supabase
      .from('usr_payments')
      .select('payment_id, amount, payment_method, payment_status, paid_at, reference_number')
      .eq('booking_id', bookingId)
      .in('payment_status', ['paid', 'partially_refunded'])
      .order('paid_at', { ascending: true }),
    supabase
      .from('adm_refunds')
      .select('refund_id, refund_code, payment_id, ticket_id, refund_status, refund_amount, refund_reference_number')
      .eq('booking_id', bookingId)
      .is('deletion_date', null)
      .neq('refund_status', 'rejected'),
  ]);

  if (paymentsRes.error) throw paymentsRes.error;
  if (refundsRes.error) throw refundsRes.error;

  const refunds = refundsRes.data ?? [];
  const payments = (paymentsRes.data ?? []).map((p) => {
    const committed = refunds
      .filter((r) => r.payment_id === p.payment_id)
      .reduce((sum, r) => sum + Number(r.refund_amount || 0), 0);
    return {
      ...p,
      committed_refunds: committed,
      remaining_refundable: Math.max(0, Number(p.amount) - committed),
    };
  });

  return { payments, refunds };
}

export async function requestRefund({ paymentId, refundAmount, refundReason = '', ticketId = null }) {
  const { data, error } = await supabase.rpc('adm_request_refund', {
    param_payment_id: paymentId,
    param_refund_amount: Number(refundAmount),
    param_refund_reason: refundReason.trim(),
    param_ticket_id: ticketId,
  });
  if (error) throw mapRefundError(error, 'Failed to request refund.');
  return data;
}

export async function reviewRefund(refundId, decision) {
  const { data, error } = await supabase.rpc('adm_review_refund', {
    param_refund_id: refundId,
    param_decision: decision,
  });
  if (error) throw mapRefundError(error, 'Failed to review refund.');
  return data;
}

export async function processRefund(refundId, referenceNumber) {
  const { data, error } = await supabase.rpc('adm_process_refund', {
    param_refund_id: refundId,
    param_reference_number: referenceNumber.trim(),
  });
  if (error) throw mapRefundError(error, 'Failed to process refund.');
  return data;
}

export async function cancelPendingRefund(refundId) {
  const { data, error } = await supabase.rpc('adm_soft_delete', {
    param_table_name: 'adm_refunds',
    param_entry_id: refundId,
  });
  if (error) throw mapRefundError(error, 'Failed to cancel refund request.');
  return data;
}