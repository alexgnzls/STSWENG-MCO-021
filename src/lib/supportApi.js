import { supabase } from "./supabase.js";

const convertUI2DB = {
    "Open": "open",
    "In Review": "review",
    "Resolved": "resolved",
    "Closed": "closed"
}

const convertDB2UI = {
    "open": "Open",
    "review": "In Review",
    "resolved": "Resolved",
    "closed": "Closed"
}

export const TICKET_ACTIONS = [
    {
        code: 'none',
        label: 'No Financial / Account Action',
        shortLabel: null,
        requiresAmount: false,
        hint: null,
    },
    {
        code: 'refund_resident_deduct_aide',
        label: 'Overcharged: Refund Resident & Deduct from Aide',
        shortLabel: 'Refund Resident · Deduct Aide',
        requiresAmount: true,
        hint: 'Refund the overcharged amount to the resident and apply a negative adjustment fee to the aide’s disbursement.',
    },
    {
        code: 'charge_resident_pay_aide',
        label: 'Underpaid: Deduct from Resident & Pay Aide',
        shortLabel: 'Charge Resident · Pay Aide',
        requiresAmount: true,
        hint: 'Collect the lacking balance from the resident and credit a positive adjustment fee to the aide’s payout.',
    },
    {
        code: 'refund_resident_only',
        label: 'Refund Resident Only',
        shortLabel: 'Refund Resident',
        requiresAmount: true,
        hint: 'Issue a refund to the resident without deducting from the aide’s payout.',
    },
    {
        code: 'pay_aide_only',
        label: 'Pay / Compensate Aide Only',
        shortLabel: 'Pay Aide',
        requiresAmount: true,
        hint: 'Credit an additional compensation or reimbursement adjustment to the aide.',
    },
    {
        code: 'issue_hit_aide',
        label: 'Issue Verified Hit to Aide',
        shortLabel: 'Hit: Aide',
        requiresAmount: false,
        hint: 'Log a verified demerit violation against the aide’s record.',
    },
    {
        code: 'issue_hit_resident',
        label: 'Issue Verified Hit to Resident',
        shortLabel: 'Hit: Resident',
        requiresAmount: false,
        hint: 'Log a verified demerit violation against the resident’s record.',
    },
    {
        code: 'rebook_service',
        label: 'Rebook / Reschedule Service',
        shortLabel: 'Rebook Service',
        requiresAmount: false,
        hint: 'Arrange a follow-up booking or schedule correction with no fee adjustment.',
    },
];

const ACTION_MAP = Object.fromEntries(TICKET_ACTIONS.map((a) => [a.code, a]));

const URGENT_UNASSIGNED_MS = 2 * 24 * 60 * 60 * 1000; // 2 days in milliseconds
/*
This function formats a category string by removing the underscore and capitalizing the first letter of each word.
If the category is null or undefined, it returns 'Other'.
 */
const formatCategory = (cat) =>
    cat ? cat.split('_').map((word) => word.charAt(0).toUpperCase() + word.slice(1)).join(' ') : 'Other';

/*
 * Format a date string from the database.
 * The format includes the month (short), day, year, and time (hour and minute).
 *
 * @param {string} date - A date string from the database.
 * @returns {string} - A formatted date string for display in the UI.
 */
const formatDate = (date) => {
    if (!date) return 'N/A';
    return new Date(date).toLocaleString('en-US', {
        month: 'short',
        day: 'numeric',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
    });
};

/*
 * Determine if a support ticket is urgent based on its status, assignment, receive date, and manual urgency flag.
 *
 * @param {Object} ticket - The support ticket object.
 * @param {string} status - The current status of the ticket (e.g., 'Open', 'Resolved', 'Closed').
 * @param {string|null} assignedEmployeeId - The ID of the employee assigned to the ticket, or null if unassigned.
 * @param {string|null} receiveDate - The date the ticket was received, or null if not available.
 * @param {boolean} manualUrgent - A flag indicating if the ticket has been manually marked as urgent.
 */
function computeIsUrgent({ status, isUnassigned, receiveDate, manualUrgent }) {
    if (status === 'Resolved' || status === 'Closed') return false;
    if (manualUrgent) return true;
    if (!isUnassigned || !receiveDate) return false;

    const ageMs = Date.now() - new Date(receiveDate).getTime();
    return ageMs >= URGENT_UNASSIGNED_MS;
}

/*
 * Format a row from the database into the format expected by the UI.
 * This includes converting status values, formatting dates, and handling missing data.
 *
 * @param {Object} row - A single row from the database representing a support case.
 */
function formatRowTicket (row) {
    const aideName = [
        row.aide?.first_name,
        row.aide?.middle_name,
        row.aide?.last_name,
        row.aide?.suffix,
    ]
        .filter(Boolean)
        .join(' ');

    const address = Array.isArray(row.booking?.address)
        ? row.booking.address[0]
        : row.booking?.address;
    const condoName = address?.condo?.name;
    const unitDetails = [address?.tower, address?.unit_number]
        .filter(Boolean)
        .join(' ');

    const payments  = Array.isArray(row.booking?.payments) ? row.booking.payments : [];
    /*
    const primaryPayment =
        payments.find((p) => String(p.payment_status).toLowerCase() === 'paid') ||
        payments[0] ||
        null;

    const paymentMethod = String(
        primaryPayment?.payment_method || row.booking?.payment_method || ''
    ).toUpperCase();

    const refunds = Array.isArray(row.booking?.refunds) ? row.booking.refunds : [];
    const activeRefund = refunds.find((r) => !r.deletion_date && String(r.refund_status).toLowerCase() !== 'rejected') || null;
    */
    const primaryPayment = payments.find((p) => ['paid', 'partially_refunded']
        .includes(String(p.payment_status).toLowerCase())) || payments[0] || null;
    /*const paymentMethod = String(primaryPayment?.payment_method || 
        row.booking?.payment_method || '').toUpperCase(); // unused? */
    const refunds = Array.isArray(row.refunds) ? row.refunds : [];
    const activeRefund = refunds.find((r) => !r.deletion_date && String(r.refund_status)
        .toLowerCase() !== 'rejected') || null;

    const residentName = row.resident?.full_name || 'N/A';
    const reporterType = row.ticket_user_type === 'aide' ? 'Aide' : 'Resident';
    const reporterName =
        row.ticket_user_type === 'aide' ? (aideName || 'N/A') : residentName;

    const actionCode = row.action_needed || 'none';
    const actionMeta = ACTION_MAP[actionCode] || TICKET_ACTIONS[0];
    const actionAmount =
        row.action_amount !== null && row.action_amount !== undefined
            ? Number(row.action_amount)
            : null;

    const status = convertDB2UI[row.ticket_status] || 'Open';
    const isManualUrgent = Boolean(row.is_urgent);

    return {
        id: row.ticket_id,
        code: row.ticket_code || 'N/A',
        category: formatCategory(row.ticket_category),
        status,
        created: formatDate(row.receive_date),
        receiveTimestamp: row.receive_date ? new Date(row.receive_date).getTime() : 0,
        reporterType,
        reporterName,
        resident: residentName,
        aide: aideName || 'N/A',
        property: condoName
            ? unitDetails
                ? `${condoName} (${unitDetails})`
                : condoName
            : 'N/A',
        booking: row.booking?.booking_code || 'N/A',
        txn: row.booking?.payment_method?.toUpperCase() || 'N/A',
        assignee: row.assigned_employee?.employee_name || 'Unassigned',
        isManualUrgent,
        isUrgent: computeIsUrgent({
            status,
            isUnassigned: !row.assigned_employee_id,
            receiveDate: row.receive_date,
            manualUrgent: isManualUrgent,
        }),
        description: row.ticket_description || '',
        notes: (row.notes || []).map((n) => ({
            id: n.note_id,
            by: n.author?.employee_name || 'Admin',
            at: formatDate(n.creation_date),
            text: n.note || '',
        })),
        resolution: row.ticket_remarks || '',
        bookingId: row.booking_id || null,
        residentId: row.resident_id || null,
        payment: primaryPayment,
        refund: activeRefund,
        isImplemented: Boolean(row.is_implemented),
        implementedAt: formatDate(row.implemented_at),
        implementedBy: row.implemented_employee?.employee_name || null,
        actionCode,
        actionLabel: row.action?.label || actionMeta.label,
        actionShortLabel: actionMeta.shortLabel,
        actionAmount,
    }
}

/*
 * Fetch all support cases from the database, including related data from employees, residents, aides, and bookings.
 *
 * @returns {Promise<Array>} - A promise that resolves to an array of formatted support cases.
 */
export async function fetchCases() {
    const { data, error } = await supabase
        .from('adm_tickets')
        .select(`
            ticket_id,
            ticket_code,
            ticket_category,
            ticket_status,
            ticket_user_type,
            ticket_description,
            ticket_remarks,
            receive_date,
            resolve_date,
            close_date,
            resident_id,
            aide_id,
            booking_id,
            assigned_employee_id,
            is_implemented,
            implemented_at,
            implemented_by,
            action_needed,
            action_amount,
            is_urgent,
            assigned_employee:adm_employees!adm_tickets_assigned_employee_id_fkey(employee_id, employee_name),
            implemented_employee:adm_employees!adm_tickets_implemented_by_fkey(employee_id, employee_name),
            resident:usr_residents(resident_id, full_name),
            aide:aide_aides(id, first_name, middle_name, last_name, suffix),
            booking:usr_bookings(
                booking_id,
                booking_code,
                payment_method,
                agreed_price,
                address:usr_resident_addresses!usr_bookings_address_fk(
                    tower,
                    unit_number,
                    condo:usr_condominiums(name)
                ),
                payments:usr_payments(
                    payment_id,
                    payment_status,
                    payment_method,
                    amount,
                    reference_number
                )
            ),
            refunds:adm_refunds(
                refund_id,
                refund_code,
                refund_status,
                refund_amount,
                refund_reference_number,
                deletion_date
            ),
            notes:adm_ticket_notes(
                note_id,
                note,
                creation_date,
                author:adm_employees!adm_ticket_notes_employee_id_fkey(employee_name)
            )
        `)
        .is('deletion_date', null)
        .order('receive_date', { ascending: false })
        .order('creation_date', { referencedTable: 'notes', ascending: true });

    if (error) {
        console.error('Error fetching cases:', error);
        throw error;
    }
    return data.map(formatRowTicket);
}

/*
 * This functions adds a note to the specified ticket in the database.
 *
 * @param {string} ticketId - The ID of the ticket to which the note will be added.
 * @param {string} noteText - The text of the note to be added.
 * @param {string} currentAdminId - The ID of the currently logged-in admin adding the note.
 *
 * @returns {Promise<Object>} - A promise that resolves to an object containing the added note's details
 */
export async function addTicketNote(ticketId, noteText, currentAdminId) {
    if (!noteText.trim()) {
        throw new Error('Note cannot be empty or consist only of spaces.');
    }

    const { data, error } = await supabase
        .from('adm_ticket_notes')
        .insert({
            ticket_id: ticketId,
            note: noteText,
            employee_id: currentAdminId
        })
        .select(`
            note_id,
            note,
            creation_date,
            author:adm_employees!adm_ticket_notes_employee_id_fkey(employee_name)
        `)
        .single();

    if (error) {
        console.error('Error adding note:', error);
        throw error;
    }

    return {
        id: data.note_id,
        by: data.author?.employee_name || 'Admin',
        at: formatDate(data.creation_date),
        text: data.note,
    }
}

/*
 * This function updates the status of an open ticket to "In Review" and assigns it to the current admin.
 * to be implemented soon: admin will be able to assign the ticket to another admin if needed
 *
 * @param {string} ticketId - The ID of the ticket to be updated.
 * @param {string} adminId - The ID of the admin who will start the review.
 */
export async function startTicketReview(ticketId, adminId) {
    const { data, error } = await supabase
        .from('adm_tickets')
        .update({
            ticket_status: convertUI2DB['In Review'],
            assigned_employee_id: adminId
        })
        .eq('ticket_id', ticketId)
        .select(`
            assigned_employee:adm_employees!adm_tickets_assigned_employee_id_fkey(employee_id, employee_name)
        `)
        .single();

    if (error) {
        console.error('Error starting ticket review:', error);
        throw error;
    }

    return data?.assigned_employee?.employee_name || 'Unassigned';
}

/*
 * This function updates the status of a ticket to "Resolved" and adds a resolution text.
 *
 * @param {string} ticketId - The ID of the ticket to be resolved.
 * @param {string} resolutionText - The text describing the resolution of the ticket.
 */
export async function resolveTicket(ticketId, resolutionText) {
    if (!resolutionText.trim()) {
        throw new Error('Note cannot be empty or consist only of spaces.');
    }

    const { data, error } = await supabase
        .from('adm_tickets')
        .update({
            ticket_status: convertUI2DB ['Resolved'],
            ticket_remarks: resolutionText,
            resolve_date: new Date().toISOString(),
        })
        .eq('ticket_id', ticketId);

    if (error) {
        console.error('Error resolving ticket:', error);
        throw error;
    }
}

/*
 * This function updates the status of a ticket to "Closed".
 *
 * @param {string} ticketId - The ID of the ticket to be closed.
 */
export async function closeTicket(ticketId) {
    const { data, error } = await supabase
        .from('adm_tickets')
        .update({
            ticket_status: convertUI2DB ['Closed'],
            close_date: new Date().toISOString(),
        })
        .eq('ticket_id', ticketId);

    if (error) {
        console.error('Error closing ticket:', error);
        throw error;
    }
}

/*
 * This function fetches all active employees from the database, which will be used for assigning tickets.
 */
export async function fetchActiveEmployees() {
    const { data, error } = await supabase
        .from('adm_employees')
        .select('employee_id, employee_name')
        .eq('is_active', true)
        .order('employee_name', { ascending: true });

    if (error) {
        console.error('Error fetching active employees:', error);
        throw error;
    }

    return data || [];
}

/*
 * This function assigns a ticket to a specific employee
 *
 * @param {string} ticketId - The ID of the ticket to be assigned.
 * @param {string} employeeId - The ID of the employee to whom the ticket will be assigned.
 */
export async function assignTicket(ticketId, employeeId) {
    const { data: employee, error: lookUpError } = await supabase
        .from('adm_employees')
        .select('employee_id, employee_name')
        .eq('employee_id', employeeId)
        .eq('is_active', true)
        .single();

    // Check if the employee exists and is active
    if (lookUpError || !employee) {
        throw new Error('Employee does not exist in the database or inactive');
    }

    // Update the ticket's assigned employee in the database
    const { error: updateError } = await supabase
        .from('adm_tickets')
        .update({
            assigned_employee_id: employeeId
        })
        .eq('ticket_id', ticketId);

    if (updateError) {
        console.error('Error assigning ticket:', updateError);
        throw updateError;
    }

    return employee
}

/*
 * This function sets the current admin as the one who implemented the ticket
 * if its implemented in real life
 *
 * @param {string} ticket - The ID of the ticked to be assigned
 * @param {boolean} isImplemented - The indicator whether a ticket has been executed
 * @adminId {string} adminId - The ID of the current admin logged in
 */
export async function setTicketImplemented(ticketId, isImplemented, adminId) {
    const payload = isImplemented
    ?  {
            is_implemented: true,
            implemented_at: new Date().toISOString(),
            implemented_by: adminId
        }
    :   {
            is_implemented: false,
            implemented_at: null,
            implemented_by: null
        }

        const { data, error } = await supabase
            .from('adm_tickets')
            .update(payload)
            .eq('ticket_id', ticketId)
            .select(`
                is_implemented,
                implemented_at,
                implemented_employee:adm_employees!adm_tickets_implemented_by_fkey(employee_id, employee_name)
            `)
        .single();

    if (error) {
        console.error('Error updating ticket implementation status:', error);
        throw error;
    }

    return {
        isImplemented: data.is_implemented,
        implementedAt: formatDate(data.implemented_at),
        implementedBy: data.implemented_employee?.employee_name || null
    }
}

/*
 * This function updates the action needed for a ticket, including the action code and amount if applicable.
 *
 * @param {string} ticketId - The ID of the ticket to be updated.
 * @param {string} actionCode - The code representing the action needed for the ticket.
 * @param {number|null} actionAmount - The amount associated with the action, if required. Defaults to null.
 */
export async function updateTicketAction(ticketId, actionCode, actionAmount = null){
    const meta = ACTION_MAP[actionCode] || TICKET_ACTIONS[0]
    const normalizedAmount =
        meta.requiresAmount && actionAmount !== '' && actionAmount !== null
            ? Number(actionAmount)
            : null;

    if (meta.requiresAmount && (normalizedAmount === null || Number.isNaN(normalizedAmount) || normalizedAmount <= 0)) {
        throw new Error('Please enter a valid peso amount greater than 0.');
    }

    const { data, error } = await supabase
        .from('adm_tickets')
        .update({
            action_needed: actionCode,
            action_amount: normalizedAmount,
        })
        .eq('ticket_id', ticketId)
        .select('action_needed, action_amount')
        .single();

    if (error) {
        console.error('Error updating ticket action: ', error);
        throw error
    }

    const savedCode = data.action_needed || 'none';
    const savedMeta = ACTION_MAP[savedCode] || TICKET_ACTIONS[0]

    return {
        actionCode: savedCode,
        actionLabel: savedMeta.label,
        actionShortLabel: savedMeta.shortLabel,
        actionAmount:
            data.action_amount !== null && data.action_amount !== undefined
                ? Number(data.action_amount)
                : null,
    };
}

/*
 * This function updates the urgency status of a ticket in the database.
 *
 * @param {string} ticketId - The ID of the ticket to be updated.
 * @param {boolean} isUrgent - A boolean indicating whether the ticket should be marked as urgent (true) or not urgent (false).
 */
export async function setTicketUrgent(ticketId, isUrgent) {
    const { data, error } = await supabase
        .from('adm_tickets')
        .update({ is_urgent: isUrgent })
        .eq('ticket_id', ticketId)
        .select('ticket_status, assigned_employee_id, receive_date, is_urgent')
        .single();

    if (error) {
        console.error('Error updating ticket urgency:', error);
        throw error;
    }

    const status = convertDB2UI[data.ticket_status] || 'Open';
    const isManualUrgent = Boolean(data.is_urgent);

    return {
        isManualUrgent,
        isUrgent: computeIsUrgent({
            status,
            assignedEmployeeId: data.assigned_employee_id,
            receiveDate: data.receive_date,
            manualUrgent: isManualUrgent,
        }),
    };
}