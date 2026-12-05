import {useState, useEffect } from "react";
import { fetchCases } from "../lib/supportApi.js";
import Metric from '../components/Metric';
import Badge from '../components/Badge';
import {cx, TD, TH} from '../lib/utils';
import CaseDrawer from "./CaseDrawer.jsx";
import {supabase} from "../lib/supabase.js";

const STATUS_PRIORITY = {
    Open: 1,
    'In Review': 2,
    Resolved: 3,
    Closed: 4,
};

export default function SupportPage() {
    const [cases, setCases] = useState([])
    const [loading, setLoading] = useState(true)
    const [filter, setFilter] = useState('All')
    const [openId, setOpenId] = useState(null)
    const STATUSES = ['Open', 'In Review', 'Resolved', 'Closed']

    function getTicketRank(ticket) {
        const isActive = ticket.status === 'Open' || ticket.status === 'In Review';

        if (isActive && ticket.isUrgent) {
            return ticket.status === 'Open' ? 1 : 2;
        }

        if (ticket.status === 'Open') return 3;
        if (ticket.status === 'In Review') return 4;
        if (ticket.status === 'Resolved') return ticket.isImplemented ? 5.5 : 5;
        if (ticket.status === 'Closed') return ticket.isImplemented ? 7 : 6;
        return 99;
    }

    // Fetch cases from Supabase on component mount
    useEffect(() => {
        let isMounted = true; // To prevent state updates if the component unmounts

        async function loadCases() {
            try {
                const tickets = await fetchCases();
                if (isMounted) {
                    setCases(tickets);
                }
            }
            catch (e) {
                console.error('Failed to fetch cases:', e.message);
            }
            finally {
                if (isMounted) {
                    setLoading(false);
                }
            }
        }

        loadCases();

        const channel = supabase
            .channel('support-ticket-real-time')
            .on('postgres_changes', { event: '*', schema: 'public', table: 'adm_tickets' }, loadCases)
            .on('postgres_changes', { event: '*', schema: 'public', table: 'adm_ticket_notes' }, loadCases)
            .subscribe();

        return () => {
            isMounted = false
            supabase.removeChannel(channel);
        };
    }, []);

    //Update a case in the state when changes are made in the CaseDrawer
    const patchCase = (id, updates) => {
        setCases((prevCases) =>
            prevCases.map((caseSelected) =>
                caseSelected.id === id ? { ...caseSelected, ...updates } : caseSelected
            )
        );
    };

    const shown = (filter === 'All'
            ? cases
            : cases.filter((caseSelected) => caseSelected.status === filter)
    )
        .slice()
        .sort((a, b) => {
            const rankDiff = getTicketRank(a) - getTicketRank(b);
            if (rankDiff !== 0) return rankDiff;
            return (b.receiveTimestamp || 0) - (a.receiveTimestamp || 0);
        });
    const selected = cases.find((caseSelected) => caseSelected.id === openId);

    return (
        <>
            <div className="grid grid-cols-2 gap-4 lg:grid-cols-4">
                {STATUSES.map((statuses) => (
                    <Metric key={statuses} label={statuses} value={cases.filter((caseSelected) => caseSelected.status === statuses).length} />
                ))}
            </div>

            <div className="mt-6 overflow-hidden rounded-xl border border-ink/10 bg-white">
                <div className="flex gap-1 border-b border-ink/10 p-2" role="tablist">
                    {['All', ...STATUSES].map((statuses) => (
                        <button key={statuses} role="tab" aria-selected={filter === statuses} onClick={() => setFilter(statuses)}
                                className={cx('rounded-lg px-3 py-1.5 text-sm font-medium', filter === statuses ? 'bg-ink text-cream' : 'text-ink/60 hover:bg-ink/5')}>
                            {statuses}
                        </button>
                    ))}
                </div>
                <div className="overflow-x-auto">
                    <table className="w-full text-sm">
                        <thead className="border-b border-ink/10">
                        <tr>{['Case', 'Resident', 'Category', 'Booking', 'Status', 'Assigned to', 'Received'].map((h) => <th key={h} className={TH}>{h}</th>)}</tr>
                        </thead>
                        <tbody className="divide-y divide-ink/5">
                        {loading ? (
                            <tr><td colSpan={7} className="px-4 py-10 text-center text-ink/50">Loading support tickets...</td></tr>
                        ) : (
                            <>
                                {shown.map((caseSelected) => (
                                    <tr key={caseSelected.id} tabIndex={0} onClick={() => setOpenId(caseSelected.id)} onKeyDown={(e) => e.key === 'Enter' && setOpenId(caseSelected.id)}
                                        className="cursor-pointer hover:bg-brand/10">
                                        <td className="px-4 py-3 whitespace-nowrap">
                                            <div className="font-mono text-sm font-medium text-gray-900">
                                                {caseSelected.code}
                                            </div>
                                            <div className="mt-1">
                                                <Badge value={caseSelected.reporterType} />
                                            </div>
                                        </td>
                                        <td className={TD}>{caseSelected.resident.split(',')[0]}</td>
                                        <td className={TD}>
                                            <div>{caseSelected.category}</div>
                                            {caseSelected.actionShortLabel && (
                                                <div className="mt-1 inline-flex items-center rounded-md bg-amber-50 px-2 py-0.5 text-[11px] font-medium text-amber-900 border border-amber-200">
                                                    {caseSelected.actionShortLabel}
                                                    {caseSelected.actionAmount !== null &&
                                                        ` · ₱${caseSelected.actionAmount.toLocaleString('en-PH', {
                                                            minimumFractionDigits: 2,
                                                            maximumFractionDigits: 2,
                                                        })}`}
                                                </div>
                                            )}
                                        </td>
                                        <td className={cx(TD, 'whitespace-nowrap')}>{caseSelected.booking}</td>
                                        {/* Status column (Status badge + Implemented badge underneath) */}
                                        <td className="px-4 py-3 whitespace-nowrap">
                                            <div className="flex flex-col items-start gap-1">
                                                <Badge value={caseSelected.status} />
                                                {caseSelected.isUrgent && <Badge value="Urgent" />}
                                                {caseSelected.isImplemented && <Badge value="Implemented" />}
                                            </div>
                                        </td>
                                        <td className={cx(TD, caseSelected.assignee === 'Unassigned' && 'text-ink/40')}>{caseSelected.assignee}</td>
                                        <td className={cx(TD, 'text-ink/60')}>{caseSelected.created}</td>
                                    </tr>
                                ))}
                                {!shown.length &&
                                    <tr>
                                        <td colSpan={7} className="px-4 py-10 text-center text-ink/50">
                                            No {filter === 'All' ? 'cases' : `${filter.toLowerCase()} cases`} right now.
                                        </td>
                                    </tr>}
                            </>
                        )}
                        </tbody>
                    </table>
                </div>
            </div>

            {selected && <CaseDrawer key={selected.id} caseSelected={selected} onPatch={patchCase} onClose={() => setOpenId(null)} />}
        </>
    );
}