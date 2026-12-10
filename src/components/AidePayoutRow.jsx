import { BTN, TD, peso, signed } from "../lib/utils";
import Badge from "./Badge";
export default function AidePayoutRow({
  group,
  open,
  status,
  canMarkAide,
  working,
  onToggle,
  onMarkProcessed,
}) {
  return (
    <>
      <tr className="hover:bg-ink/[0.02]">
        <td className={TD}>
          <div className="font-semibold text-ink">{group.name}</div>
          {group.phone && <div className="mt-0.5 text-xs text-ink/50">{group.phone}</div>}
        </td>
        <td className={TD}>
          <button
            type="button"
            onClick={onToggle}
            aria-expanded={open}
            className="underline decoration-brand decoration-2 underline-offset-4 hover:text-ink/80"
          >
            {group.items.length} booking{group.items.length === 1 ? '' : 's'}
          </button>
        </td>
        <td className={TD}>{peso(group.gross)}</td>
        <td className={`${TD} text-ink/70`}>{signed(-group.commission)}</td>
        <td className={TD}>{signed(group.adjustment)}</td>
        <td className={`${TD} font-semibold`}>{peso(group.grand_total)}</td>
        <td className={TD}>
          <Badge value={status} />
          {group.refs.length > 0 && (
            <div className="mt-0.5 font-mono text-[11px] text-ink/50">
              {group.refs.join(', ')}
            </div>
          )}
        </td>
        <td className={`${TD} text-right`}>
          {group.complete ? (
            <span className="text-xs font-medium text-ink/50">Locked</span>
          ) : (
            <button
              type="button"
              className={BTN.ghost}
              disabled={!canMarkAide || working}
              onClick={onMarkProcessed}
              title={
                canMarkAide
                  ? 'Mark this aide payout as processed and lock it'
                  : 'Review the payroll period first'
              }
            >
              Mark processed
            </button>
          )}
        </td>
      </tr>

      {open && (
        <tr className="bg-cream/60">
          <td colSpan={8} className="px-4 py-3">
            <table className="w-full text-xs">
              <thead>
                <tr className="border-b border-ink/10 text-left text-ink/50">
                  <th className="py-1.5 pr-3 font-medium">Disbursement</th>
                  <th className="py-1.5 pr-3 font-medium">Booking</th>
                  <th className="py-1.5 pr-3 font-medium">Gross</th>
                  <th className="py-1.5 pr-3 font-medium">Commission</th>
                  <th className="py-1.5 pr-3 font-medium">Adjustment</th>
                  <th className="py-1.5 pr-3 font-medium">Grand Total</th>
                  <th className="py-1.5 text-right font-medium">Status</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-ink/5">
                {group.items.map((d) => {
                  const paymentTag = d.booking?.payment_method
                    ? d.booking.payment_method.toUpperCase()
                    : null;
                  return (
                    <tr key={d.disbursement_id}>
                      <td className="py-1.5 pr-3 font-mono font-medium text-ink">
                        {d.disbursement_code || d.disbursement_id.slice(0, 8)}
                      </td>
                      <td className="py-1.5 pr-3">
                        <span className="font-mono font-medium text-ink">
                          {d.booking?.booking_code || `${d.booking_id.slice(0, 8)}...`}
                        </span>
                        {d.booking && (
                          <span className="ml-2 text-ink/50">
                            {[d.booking.service_type, paymentTag].filter(Boolean).join(' | ')}
                          </span>
                        )}
                      </td>
                      <td className="py-1.5 pr-3">{peso(d._gross)}</td>
                      <td className="py-1.5 pr-3 text-ink/70">
                        {signed(-d._commission)} ({Math.round(d._rate * 100)}%)
                      </td>
                      <td className="py-1.5 pr-3">{signed(d._adjustment)}</td>
                      <td className="py-1.5 pr-3 font-semibold">{peso(d._grand_total)}</td>
                      <td className="py-1.5 text-right">
                        <Badge value={d.processed_date ? 'Processed' : 'Pending'} />
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </td>
        </tr>
      )}
    </>
  );
}
