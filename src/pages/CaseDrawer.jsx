import {useState, useEffect, useRef} from 'react'
import { supabase } from "../lib/supabase.js";
import {
    addTicketNote,
    startTicketReview,
    resolveTicket,
    closeTicket,
    fetchActiveEmployees,
    assignTicket,
    setTicketImplemented,
    TICKET_ACTIONS,
    updateTicketAction, setTicketUrgent
} from "../lib/supportApi.js";
import {cx, BTN, INPUT} from '../lib/utils'
import Badge from "../components/Badge.jsx";
import TicketRefundBox from "../components/TicketRefundBox.jsx";

/**
 * Case drawer. One scroll: linked records (D04) > complaint > notes (D05) > resolution (D07).
 * The footer action follows the state machine Open > In Review > Resolved > Closed.
 */

export default function CaseDrawer({ caseSelected, onPatch, onClose }) {
    const [note, setNote] = useState('')
    const [resolution, setResolution] = useState(caseSelected.resolution)
    const [saving, setSaving] = useState(false);
    const [actionError, setActionError] = useState('');

    const [assignOpen, setAssignOpen] = useState(false);
    const [employees, setEmployees] = useState([]);
    const [searchQuery, setSearchQuery] = useState('');
    const [assignError, setAssignError] = useState(null);
    const dropdownRef = useRef(null);
    const [actionDropdownOpen, setActionDropdownOpen] = useState(false);
    const actionDropdownRef = useRef(null);

    const [actionCode, setActionCode] = useState(caseSelected.actionCode || 'none');
    const [savingAction, setSavingAction] = useState(false);
    const [actionAmount, setActionAmount] = useState(
        caseSelected.actionAmount !== null && caseSelected.actionAmount !== undefined
            ? String(caseSelected.actionAmount)
            : ''
    );

    const selectedActionMeta =
        TICKET_ACTIONS.find((a) => a.code === actionCode) || TICKET_ACTIONS[0];

    const isActionDirty =
        actionCode !== (caseSelected.actionCode || 'none') ||
        (selectedActionMeta.requiresAmount
            ? Number(actionAmount || 0) !== Number(caseSelected.actionAmount || 0)
            : false);
    
    const isRefundManaged =
        caseSelected.actionCode === 'refund_resident_deduct_aide' ||
        caseSelected.actionCode === 'refund_resident_only';

    //Load active employees for assignment dropdown
    useEffect(() => {
        if (!assignOpen) return; // Only fetch when dropdown is open
        let isMounted = true; // To prevent state updates if the component unmounts

        fetchActiveEmployees()
            .then((list) => { if (isMounted) setEmployees(list); })
            .catch(() => { if (isMounted) setAssignError('Could not load employees.'); });

        return () => { isMounted = false; }
    }, [assignOpen]);

    // Close the assignment dropdown when clicking outside of it
    useEffect(() => {
        const handleClickOutside = (event) => {
            if (dropdownRef.current && !dropdownRef.current.contains(event.target)) {
                setAssignOpen(false);
                setAssignError('');
            }
        }

        document.addEventListener('mousedown', handleClickOutside);
        return () => document.removeEventListener('mousedown', handleClickOutside);
    }, []);

    useEffect(() => {
        const handleClickOutside = (event) => {
            if (dropdownRef.current && !dropdownRef.current.contains(event.target)) {
                setAssignOpen(false);
                setAssignError('');
            }
            if (actionDropdownRef.current && !actionDropdownRef.current.contains(event.target)) {
                setActionDropdownOpen(false);
            }
        };

        document.addEventListener('mousedown', handleClickOutside);
        return () => document.removeEventListener('mousedown', handleClickOutside);
    }, []);

    const getCurrentUserId = async () => {
        const { data: { user }, error } = await supabase.auth.getUser();
        if (error || !user) {
            throw new Error('Your session expired. Please sign in again.');
        }
        return user.id;
    }
    // Filter employees based on search query
    const filteredEmployees = employees.filter((employee) =>
        employee.employee_name.toLowerCase().includes(searchQuery.trim().toLowerCase())
    );

    // Handle selecting an assignee from the dropdown
    const handleSelectAssignee = async (employee) => {
        if (saving) return;
        setSaving(true);
        setAssignError('');

        try {
            const assigned = await assignTicket(caseSelected.id, employee.employee_id);
            onPatch(caseSelected.id, {
                assignee: assigned.employee_name,
                isUrgent: caseSelected.isManualUrgent,
            });
            setAssignOpen(false);
            setSearchQuery('');
        } catch (error) {
            setAssignError(error.message || 'Failed to assign ticket. Please try again.');
        } finally {
            setSaving(false);
        }
    }

    // Handle pressing Enter in the search input to select an exact match
    const handleSearchKeyDown = async (e) => {
        if (e.key !== 'Enter') return;
        e.preventDefault();
        const exactMatch = employees.find(
            (employee) => employee.employee_name.toLowerCase() === searchQuery.trim().toLowerCase());
        if (exactMatch) {
            await handleSelectAssignee(exactMatch);
        } else {
            setAssignError('No matching employee found.');
        }
    }


    const handleAddNote = async () => {
        if (!note.trim() || saving) return; // prevent adding empty notes or adding multiple notes while saving
        setSaving(true);
        setAssignError('')
        try {
            const userId =  await getCurrentUserId()
            const savedNote = await addTicketNote(caseSelected.id, note.trim(), userId);

            onPatch(caseSelected.id, { notes: [...caseSelected.notes, savedNote] });
            setNote('');
        } catch (error) {
            setActionError(error.message || 'Failed to add note.');
        } finally {
            setSaving(false);
        }
    };

    /*
        Start review: Open -> In Review, assign to self if unassigned
        - PATCH /support-cases/:id { status: 'In Review', assignee: 'You' }
     */
    const startReview = async () => {
        if (saving) return; // prevent multiple clicks while saving
        setSaving(true);
        setActionError('');
        try {
            const userId =  await getCurrentUserId();
            const assigneeName =await startTicketReview(caseSelected.id, userId);
            await onPatch(caseSelected.id, { status: 'In Review', assignee: assigneeName })
        }
        catch (error) {
            setActionError(error.message || 'Failed to start review.');
        }
        finally {
            setSaving(false);
        }
    }

    /*
        Resolve ticket: In Review -> Resolved, requires resolution text
        - PATCH /support-cases/:id { status: 'Resolved', resolution: '...' }
     */
    const handleResolveTicket = async () => {
        if (!resolution.trim() || saving) return; // don't resolve without resolution text
        setSaving(true);
        setActionError('')
        try {
            const userId =  await getCurrentUserId();
            const assignedEmployee = await assignTicket(caseSelected.id, userId); // ensure the ticket is assigned to the current user before resolving
            const assignedName =
                typeof assignedEmployee === 'string' ? assignedEmployee : assignedEmployee.employee_name || 'Unassigned';
            await resolveTicket(caseSelected.id, resolution.trim());
            await onPatch(caseSelected.id, { status: 'Resolved', resolution, assignee: assignedName?.employee_name || caseSelected.assignee })
        }
        catch (error) {
            setActionError(error.message || 'Failed to resolve ticket.');
        }
        finally {
            setSaving(false);
        }
    }

    /*
        Close ticket: Resolved -> Closed
        - PATCH /support-cases/:id { status: 'Closed' }
     */
    const handleCloseTicket = async () => {
        if (saving) return; // prevent multiple clicks while saving
        setSaving(true);
        setActionError('');
        try {
            await closeTicket(caseSelected.id);
            await onPatch(caseSelected.id, { status: 'Closed' })
        }
        catch (error) {
            setActionError(error.message || 'Failed to close ticket.');
        }
        finally {
            setSaving(false);
        }
    };

    const links = [
        ['Resident', caseSelected.resident],
        ['Aide', caseSelected.aide],
        ['Booking', caseSelected.booking],
        ['Property', caseSelected.property],
        ['Transaction', caseSelected.txn]]

    return (
        <div className="fixed inset-0 z-40 flex justify-end bg-ink/40" onClick={onClose}>
            <aside className="flex h-full w-full max-w-lg flex-col bg-white shadow-2xl" onClick={(e) => e.stopPropagation()}>
                <header className="border-b border-ink/10 p-5">
                    <div className="flex items-start justify-between gap-3">
                        <div>
                            <div className="flex items-center gap-2">
                                <h2 className="text-lg font-semibold">{caseSelected.code}</h2>
                                <Badge value={caseSelected.status} />
                                {caseSelected.isUrgent && <Badge value="Urgent" />}
                                {caseSelected.isImplemented && <Badge value="Implemented" />}
                            </div>

                            <div className="relative mt-1 flex items-center gap-1.5 text-sm text-ink/60" ref={dropdownRef}>
                                <div>
                                    <div className="flex items-center gap-1.5">
                                        <span>{caseSelected.category}, assigned to</span>
                                        <button
                                            type="button"
                                            disabled={caseSelected.status === 'Closed' || saving}
                                            onClick={() => {
                                                setAssignOpen((prev) => !prev);
                                                setSearchQuery('');
                                                setAssignError('');
                                            }}
                                            className={cx(
                                                'inline-flex items-center gap-1 rounded-md px-2 py-0.5 font-medium transition-colors',
                                                caseSelected.status === 'Closed'
                                                    ? 'cursor-default text-ink/70'
                                                    : 'bg-ink/5 text-ink hover:bg-brand/30 cursor-pointer'
                                            )}
                                        >
                                            {caseSelected.assignee}
                                            {caseSelected.status !== 'Closed' && <span className="text-xs opacity-60">▾</span>}
                                        </button>
                                    </div>
                                    <span>
                                        Filed by <strong>{caseSelected.reporterType}</strong>
                                    </span>
                                </div>

                                {assignOpen && (
                                    <div className="absolute left-0 top-full z-50 mt-1.5 w-64 rounded-xl border border-ink/15 bg-white p-2 shadow-xl">
                                        <input
                                            type="text"
                                            autoFocus
                                            value={searchQuery}
                                            onChange={(e) => {
                                                setSearchQuery(e.target.value);
                                                setAssignError('');
                                            }}
                                            onKeyDown={handleSearchKeyDown}
                                            placeholder="Type employee name..."
                                            className={cx(INPUT, 'py-1.5 text-xs')}
                                        />

                                        {assignError && (
                                            <p role="alert" className="mt-1.5 px-1 text-xs text-red-600">{assignError}</p>
                                        )}

                                        <ul className="mt-1.5 max-h-44 overflow-y-auto divide-y divide-ink/5 text-sm">
                                            {filteredEmployees.map((employee) => (
                                                <li key={employee.employee_id}>
                                                    <button
                                                        type="button"
                                                        disabled={saving}
                                                        onClick={() => handleSelectAssignee(employee)}
                                                        className="flex w-full items-center justify-between rounded-lg px-2.5 py-2 text-left hover:bg-brand/20"
                                                    >
                                                        <span className="font-medium text-ink">{employee.employee_name}</span>
                                                        <span className="text-xs capitalize text-ink/50">{employee.employee_role}</span>
                                                    </button>
                                                </li>
                                            ))}
                                            {!filteredEmployees.length && (
                                                <li className="px-2.5 py-3 text-center text-xs text-ink/50">
                                                    No matching employee found.
                                                </li>
                                            )}
                                        </ul>
                                    </div>
                                )}
                            </div>
                        </div>

                        <button onClick={onClose} aria-label="Close case panel" className={BTN.ghost}>Close</button>
                    </div>

                    {(caseSelected.status === 'Open' || caseSelected.status === 'In Review') && (
                        <div className="mt-3 flex items-center justify-between gap-3 rounded-xl border border-ink/10 bg-cream/60 px-3.5 py-2 text-xs">
                            <span className="text-ink/70">
                                {caseSelected.isUrgent
                                    ? caseSelected.isManualUrgent
                                        ? 'Manually marked as urgent.'
                                        : 'Auto-flagged urgent (unassigned for 2+ days).'
                                    : 'Standard priority'}
                            </span>
                            <button
                                type="button"
                                disabled={saving}
                                onClick={async () => {
                                    try {
                                        setSaving(true);
                                        const updated = await setTicketUrgent(
                                            caseSelected.id,
                                            !caseSelected.isManualUrgent
                                        );
                                        onPatch(caseSelected.id, updated);
                                    } catch (err) {
                                        setActionError(err.message || 'Failed to update urgency.');
                                    } finally {
                                        setSaving(false);
                                    }
                                }}
                                className="shrink-0 whitespace-nowrap rounded-md border border-ink/15 bg-white px-2.5 py-1 font-medium text-ink hover:bg-brand/20"
                            >
                                {caseSelected.isManualUrgent ? 'Remove manual urgent' : 'Mark urgent'}
                            </button>
                        </div>
                    )}
                </header>

                <div className="flex-1 space-y-6 overflow-y-auto p-5">
                    {actionError && (
                        <p role="alert" className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700">
                            {actionError}
                        </p>
                    )}

                    <section>
                        <h3 className="mb-2 text-sm font-semibold">Linked records</h3>
                        <dl className="divide-y divide-ink/5 rounded-lg border border-ink/10 text-sm">
                            {links.map(([k, v]) => (
                                <div key={k} className="flex justify-between gap-4 px-3 py-2">
                                    <dt className="text-ink/50">{k}</dt>
                                    <dd className="text-right font-medium">{v}</dd>
                                </div>
                            ))}
                        </dl>
                    </section>

                    <section>
                        <h3 className="mb-2 text-sm font-semibold">Complaint</h3>
                        <p className="rounded-lg bg-cream p-3 text-sm leading-relaxed">{caseSelected.description}</p>
                    </section>

                    <section>
                        <h3 className="mb-2 text-sm font-semibold">Notes and responses</h3>
                        <ul className="space-y-2">
                            {caseSelected.notes.map((note, i) => (
                                <li key={note.id || i} className="rounded-lg border border-ink/10 p-3 text-sm">
                                    <p>{note.text}</p>
                                    <p className="mt-1 text-xs text-ink/50">{note.by}, {note.at}</p>
                                </li>
                            ))}
                            {!caseSelected.notes.length && (
                                <li className="text-sm text-ink/50">No notes yet. Record every call or message so the history is complete.</li>
                            )}
                        </ul>
                        {caseSelected.status !== 'Closed' && (
                            <div className="mt-3 flex gap-2">
                                <input
                                    className={INPUT}
                                    value={note}
                                    disabled={saving}
                                    placeholder="Add a note or response"
                                    onChange={(e) => setNote(e.target.value)}
                                />
                                <button className={BTN.dark} onClick={handleAddNote} disabled={!note.trim() || saving}>
                                    Add note
                                </button>
                            </div>
                        )}
                    </section>

                    <section className="rounded-xl border border-ink/10 bg-white p-3.5">
                        <div className="flex items-center justify-between">
                            <h3 className="text-sm font-semibold text-ink">Action needed</h3>
                            {caseSelected.actionCode && caseSelected.actionCode !== 'none' && !isActionDirty && (
                                <span className="text-xs font-medium text-emerald-700">Saved</span>
                            )}
                        </div>

                        <div className="relative mt-2" ref={actionDropdownRef}>
                            <button
                                type="button"
                                disabled={caseSelected.status === 'Closed' || savingAction}
                                onClick={() => setActionDropdownOpen((prev) => !prev)}
                                className={cx(
                                    'flex w-full items-center justify-between gap-2 rounded-lg px-3 py-2 text-left text-sm font-medium transition-colors',
                                    caseSelected.status === 'Closed'
                                        ? 'cursor-default bg-ink/5 text-ink/70'
                                        : 'bg-ink/5 text-ink hover:bg-brand/30 cursor-pointer'
                                )}
                            >
                                <span className="truncate">{selectedActionMeta.label}</span>
                                {caseSelected.status !== 'Closed' && (
                                    <span className="text-xs opacity-60">▴</span>
                                )}
                            </button>

                            {actionDropdownOpen && (
                                <div className="absolute bottom-full left-0 right-0 z-50 mb-1.5 rounded-xl border border-ink/15 bg-white p-2 shadow-xl">
                                    <ul className="max-h-56 overflow-y-auto divide-y divide-ink/5 text-sm">
                                        {TICKET_ACTIONS.map((act) => {
                                            const isSelected = act.code === actionCode;
                                            return (
                                                <li key={act.code}>
                                                    <button
                                                        type="button"
                                                        onClick={() => {
                                                            setActionCode(act.code);
                                                            setActionError('');
                                                            setActionDropdownOpen(false);
                                                            if (!act.requiresAmount) {
                                                                setActionAmount('');
                                                            }
                                                        }}
                                                        className={cx(
                                                            'flex w-full items-center justify-between gap-2 rounded-lg px-2.5 py-2 text-left transition-colors hover:bg-brand/20',
                                                            isSelected && 'bg-brand/25'
                                                        )}
                                                    >
                                                        <span className="font-medium text-ink">{act.label}</span>
                                                        {act.requiresAmount && (
                                                            <span className="shrink-0 text-xs text-ink/50">PHP</span>
                                                        )}
                                                    </button>
                                                </li>
                                            );
                                        })}
                                    </ul>
                                </div>
                            )}
                        </div>

                        {selectedActionMeta.requiresAmount && (
                            <div className="mt-3">
                                <label className="block text-xs font-medium text-ink/70">
                                    Adjustment amount (PHP)
                                </label>
                                <div className="relative mt-1">
                                    <span className="pointer-events-none absolute inset-y-0 left-3 flex items-center text-sm text-ink/50">
                                        ₱
                                    </span>
                                    <input
                                        type="number"
                                        min="0.01"
                                        step="0.01"
                                        placeholder="0.00"
                                        disabled={caseSelected.status === 'Closed' || savingAction}
                                        value={actionAmount}
                                        onChange={(e) => {
                                            setActionAmount(e.target.value);
                                            setActionError('');
                                        }}
                                        className={cx(INPUT, 'pl-7')}
                                    />
                                </div>
                            </div>
                        )}

                        {selectedActionMeta.hint && (
                            <p className="mt-2.5 rounded-lg bg-cream px-3 py-2 text-xs leading-relaxed text-ink/80">
                                {selectedActionMeta.hint}
                            </p>
                        )}

                        {isActionDirty && (
                            <div className="mt-3 flex justify-end">
                                <button
                                    type="button"
                                    disabled={savingAction}
                                    onClick={async () => {
                                        try {
                                            setSavingAction(true);
                                            setActionError('');
                                            const updated = await updateTicketAction(
                                                caseSelected.id,
                                                actionCode,
                                                actionAmount
                                            );
                                            onPatch(caseSelected.id, updated);
                                        } catch (err) {
                                            setActionError(err.message || 'Failed to save action.');
                                        } finally {
                                            setSavingAction(false);
                                        }
                                    }}
                                    className={BTN.dark}
                                >
                                    {savingAction ? 'Saving...' : 'Save action'}
                                </button>
                            </div>
                        )}
                    </section>
                    <TicketRefundBox caseSelected={caseSelected} isActionDirty={isActionDirty} />

                    {caseSelected.status !== 'Open' && (
                        <section>
                            <h3 className="mb-2 text-sm font-semibold">Resolution</h3>
                            <textarea
                                rows={3}
                                className={INPUT}
                                value={resolution}
                                disabled={caseSelected.status !== 'In Review' || saving}
                                placeholder="Describe how the issue was resolved"
                                onChange={(e) => setResolution(e.target.value)}
                            />
                        </section>
                    )}
                </div>

                {(caseSelected.status === 'Resolved' || caseSelected.status === 'Closed' || caseSelected.isImplemented) && (
                    <div className="mt-4 rounded-lg border border-gray-200 bg-gray-50 p-3.5">
                        <div className="flex items-center justify-between gap-3">
                            <div>
                                {caseSelected.isImplemented && (
                                    <p className="mt-1 text-xs text-emerald-700">
                                        Implemented{caseSelected.implementedBy ? ` by ${caseSelected.implementedBy}` : ''}
                                        {caseSelected.implementedAt ? ` on ${caseSelected.implementedAt}` : ''}
                                    </p>
                                )}
                            </div>

                            {!isRefundManaged && (
                                <button
                                    type="button"
                                    onClick={async () => {
                                        const nextVal = !caseSelected.isImplemented;
                                        try {
                                            const userId = await getCurrentUserId();
                                            const updated = await setTicketImplemented(caseSelected.id, nextVal, userId);
                                            onPatch(caseSelected.id, { ...caseSelected, ...updated });
                                        } catch (error) {
                                            console.error('Error updating implementation status:', error);
                                        }
                                    }}
                                    className={`px-3 py-1.5 rounded-md text-xs font-medium border transition ${
                                        caseSelected.isImplemented
                                            ? 'bg-white text-gray-700 border-gray-300 hover:bg-gray-100'
                                            : 'bg-emerald-600 text-white border-emerald-600 hover:bg-emerald-700'
                                    }`}
                                >
                                    {caseSelected.isImplemented ? 'Undo Implemented' : 'Mark as Implemented'}
                                </button>
                            )}
                        </div>
                    </div>
                )}

                <footer className="border-t border-ink/10 p-4">
                    {caseSelected.status === 'Open' && (
                        <button className={cx(BTN.primary, 'w-full')} onClick={startReview} disabled={saving}>
                            Start review
                        </button>
                    )}
                    {caseSelected.status === 'In Review' && (
                        <button className={cx(BTN.primary, 'w-full')} onClick={handleResolveTicket} disabled={!resolution.trim() || saving}>
                            Resolve case
                        </button>
                    )}
                    {caseSelected.status === 'Resolved' && (
                        <button className={cx(BTN.dark, 'w-full')} onClick={handleCloseTicket} disabled={saving}>
                            Close case
                        </button>
                    )}
                    {caseSelected.status === 'Closed' && (
                        <p className="text-center text-sm text-ink/50">This case is closed and kept in the support history.</p>
                    )}
                </footer>
            </aside>
        </div>
    );
}