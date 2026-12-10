# D13–D15 — Payroll eligibility, review and payout

- **D13**: only completed, payable bookings appear in payroll.
- **D14**: totals are reviewed before a payroll is processed.
- **D15**: a processed Manong payout is locked and never paid again.

Tests come in three layers:

| Layer | File | Runs where |
| --- | --- | --- |
| Unit (Vitest) | `src/lib/payrollApi.test.js` | `npm test`, so every CI push |
| UI (Robot + Selenium) | `tests/e2e/suites/D13_*.robot`, `D14_*.robot`, `D15_*.robot` | Locally against the QA backend |
| Server (Robot, no browser) | `tests/e2e/suites/D13_D15_payroll_server_rules.robot` | Locally against the QA backend |

The UI suites import the browser, admin login and display name from `tests/e2e/resources/common.robot`. Shared payroll keywords live in `tests/e2e/resources/payroll.robot`. The server suite calls the database functions through `tests/e2e/resources/PayrollServer.py`, which signs in with the same admin login.

## The rules being tested

These come from the Supabase functions (`adm_create_payroll`, `adm_get_payroll_exclusions`, `adm_review_payroll`, `adm_process_aide_payout`, `adm_process_payroll`, `adm_soft_delete`, `adm_sync_disbursement_holds`).

- **Payable:** a payout row is created once a booking is **Completed**, has a Manong, and has a **paid** (or partially refunded) payment. A new payroll with auto-assign takes every unassigned payout created within its dates.
- **Held out:** a booking stays out of payroll while it has a ticket that is **Open or In Review**, a resolved ticket whose money action (refund and deduct, charge and pay, pay aide) is **not implemented**, or a refund that is **pending or approved**. Raising a dispute pulls the booking out of a Draft *or Reviewed* payroll. Clearing it puts the booking back only into a **Draft** payroll that covers its date.
- **Exclusion reasons** shown under "Excluded from this run":
  - `Booking cancelled` / `Booking declined`
  - `Not completed (<Status>)`
  - `No aide assigned`
  - `No payment recorded`
  - `Payment <status>`
  - `Open dispute (TKT-…)`
  - `Unimplemented ticket action (TKT-…)`
  - `Pending refund (RFD-…)`
  - `Already paid in <payroll>`
  - `Assigned to <payroll>`
  - `Unassigned (eligible for draft)`
- **Review:** only a Draft with at least one booking and no disputed booking can be marked Reviewed. Return to draft works only while nothing has been paid.
- **Payout:** only a Reviewed payroll can pay out. Paying a Manong twice is refused, and paying the last pending Manong finalizes the payroll. "Process payroll" keeps references that were already entered. A Processed payroll cannot be edited, reopened or deleted.
- **Deleting a payroll** (if nothing is paid) hands its bookings back so a new payroll can take them.

## Fixtures (QA backend as of 8 Dec 2026)

Defaults point at the current QA data. Override any of them with an environment variable. A case whose variable is empty is **skipped**, not failed.

The D13 booking lists belong to PR-1005's period, so they are filled in **only when D13 runs on PR-1005**. If you point `D13_PAYROLL_CODE` at another payroll, give that payroll's own `D13_*_BOOKINGS` lists. Otherwise the booking cases skip with a warning and only TC-D13-07/08 run. An `export` lasts for the whole terminal session, so run `unset D13_PAYROLL_CODE` to go back to the default.

| Payroll | Status | Used by |
| --- | --- | --- |
| PR-1005-20261208 | Processed, Dec 4–7 2026: 5 paid bookings, 13 excluded | D13 cases, TC-D14-01, TC-D14-07, server cases S04–S07 |
| PR-1011-20261208 | Reviewed, Sep 3–Dec 3 2026: 3 Manongs, nothing paid | D14 review fixture (moved to Draft for the run, then back to Reviewed) |
| PR-1004-20261208 | Draft, Jan 21–23 2026, empty | TC-D14-03 |

| Variable | Default | What it is |
| --- | --- | --- |
| `D13_PAYROLL_CODE` | PR-1005-20261208 | Payroll whose bookings D13 checks |
| `D13_PAID_BOOKINGS` | BK-1004-20261207, BK-1003-20261206, BK-1006-20261204, BK-1010-20261204, BK-1019-20261204 | Completed, paid, any complaint settled |
| `D13_CANCELLED_BOOKINGS` | BK-1009-20261206, BK-1015-20261206 | Cancelled |
| `D13_NOT_COMPLETED_BOOKINGS` | BK-1020-20261207, BK-1013-20261207, BK-1014-20261207 | Requested, Confirmed, Billing |
| `D13_OPEN_DISPUTE_BOOKINGS` | BK-1017-20261207, BK-1002-20261205 | Ticket Open / In Review |
| `D13_UNSETTLED_ACTION_BOOKINGS` | BK-1022-20261206, BK-1011-20261205 | Ticket action not implemented (BK-1022 also has an approved refund) |
| `D13_RESOLVED_COMPLAINT_BOOKINGS` | BK-1004-20261207, BK-1010-20261204, BK-1006-20261204 | Resolved complaint (BK-1006's ₱450 deduction was implemented) |
| `D14_PAYROLL_CODE` | PR-1011-20261208 | Draft, or Reviewed with nothing paid, that has bookings |
| `D14_PROCESSED_PAYROLL_CODE` | PR-1005-20261208 | Any Processed payroll |
| `D14_EMPTY_PAYROLL_CODE` | PR-1004-20261208 | An empty Draft. If blank, TC-D14-03 creates one over `D14_EMPTY_START_DATE`–`D14_EMPTY_END_DATE` (2031-01-01 to 2031-01-15) and deletes it |
| `D15_PAYROLL_CODE` | *none* | A **fresh** Draft or Reviewed payroll with 2+ Manongs and nothing paid. **Each run uses it up** |
| `SERVER_PROCESSED_PAYROLL_CODE` | PR-1005-20261208 | Processed payroll for the server guards |
| `SERVER_EMPTY_START_DATE` / `SERVER_EMPTY_END_DATE` | 2031-02-01 / 2031-02-15 | Unused dates for the server suite's throwaway draft |
| `BOOKING_COMPLETED_STATUS` | completed | Stored booking status of a finished job (compared ignoring case) |

The exclusion list is worked out live. If a ticket in PR-1005's period is resolved or a booking changes status, that booking's expected reason changes too, so update the matching `D13_*` variable.

**D15 has no spare payroll right now.** PR-1011 is the only payroll that qualifies, and it is also D14's fixture. Running D15 on it pays all three Manongs for real (in QA). After that, D14 needs a new Draft. For repeated D15 runs, the team needs new completed, paid bookings in a period no payroll covers yet. Then create a payroll there with auto-assign on.

The **Data** column below says what a case does to the QA data:

- **Read-only**: only reads.
- **Reversible**: changes something and puts it back.
- **Uses up**: pays out the D15 payroll for good.
- **Only if broken**: changes data only when the rule it checks is missing.

## D13 — Only completed, payable bookings appear (UI)

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D13-01 | Positive | Read-only | Open PR-1005 and expand every Manong. Each paid booking is listed under a Manong, not under "Excluded from this run". |
| TC-D13-02 | Negative | Read-only | The cancelled bookings are not under any Manong. Each is excluded as `Booking cancelled`. |
| TC-D13-03 | Negative | Read-only | Requested, Confirmed and Billing bookings are excluded as `Not completed (<Status>)`. |
| TC-D13-04 | Negative | Read-only | Bookings with an Open or In Review ticket are excluded as `Open dispute (TKT-…)`. |
| TC-D13-05 | Negative | Read-only | Bookings with an unimplemented ticket action or a pending/approved refund are excluded as `Unimplemented ticket action (TKT-…)` or `Pending refund (…)`. |
| TC-D13-06 | Edge | Read-only | Bookings whose complaint is Resolved or Closed, with any money action implemented, are paid. |
| TC-D13-07 | Edge | Read-only | Works on any payroll. Nothing is both paid and excluded or listed twice, every excluded booking has a reason, and the "N excluded" badge matches. |
| TC-D13-08 | Edge | Read-only | On a Reviewed or Processed payroll, no booking is excluded as `Unassigned (eligible for draft)`. That reason would mean a payable booking can no longer be paid. |

## D14 — Review totals before processing (UI)

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D14-01 | Positive | Read-only | On PR-1011 and PR-1005, Gross + Commission + Adjustments = Net payout. The Manong rows add up to each card. Each Manong's bookings add up to their Final Payout, and each booking's Grand Total = Gross − Commission + Adjustment. The "N bookings" hint matches. |
| TC-D14-02 | Negative | Read-only | On the Draft, "Mark as reviewed" is disabled until "I checked the totals" is ticked, and disabled again when unticked. There is no "Process payroll" and no usable "Mark processed". |
| TC-D14-03 | Negative | Read-only | On the empty Draft PR-1004, the checkbox and "Mark as reviewed" are disabled ("Add eligible disbursements before reviewing"). |
| TC-D14-04 | Positive | Reversible | Mark the Draft as reviewed. The status becomes Reviewed, "Reviewed by <admin>" shows, the totals stay identical, and the payout buttons turn on. "Return to draft" restores Draft with the same totals and removes "Reviewed by". |
| TC-D14-05 | Negative | Read-only | Tick the checkbox, switch to another payroll and back. The tick is gone. |
| TC-D14-06 | Negative | Uses up | Runs inside the D15 suite. After one payout, "Return to draft" is disabled with its explanation, and the server refuses a direct reopen. |
| TC-D14-07 | Negative | Read-only | Processed PR-1005 shows "Finalized & locked", offers no review, delete or payment buttons, and every row is Locked. |

## D15 — Mark a Manong's payout processed (UI)

These cases run in order as one payment run on `D15_PAYROLL_CODE`. There is no default.

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D15-01 | Negative | Reversible | In Draft, every "Mark processed" is disabled ("Review the payroll period first") and there is no "Process payroll". |
| TC-D15-02 | Negative | Reversible | Review the payroll, open the confirm dialog for the first Manong, type a reference and Cancel. After a reload the payout is still Pending, with no reference. |
| TC-D15-03 | Positive | Uses up | Mark the first Manong processed with a unique reference. The dialog quotes their Final Payout. Their row shows Processed, the reference and Locked, the others stay Pending, the hint reads "1 of N processed", and all of this survives a reload. |
| TC-D14-06 | Negative | Uses up | See D14. |
| TC-D15-04 | Negative | Uses up | Calling the payout function again for that Manong is refused, their records are unchanged, and the new reference never shows. |
| TC-D15-05 | Positive | Uses up | "Process payroll" quotes the sum of the still-pending payouts. After confirming: status Processed, "Finalized & locked", every row Locked, the first Manong keeps their own reference, Net payout equals the reviewed amount, and "Total Disbursed" rises by that amount. |
| TC-D15-06 | Negative | Uses up | Creating a payroll over the same dates is refused ("Bound on date range overlaps with an existing active payroll."). |

## Server rules (no browser)

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D15-S01 | Negative | Read-only | Across all payrolls, no booking has more than one processed payout. |
| TC-D15-S02 | Negative | Read-only | No booking appears more than once across live payrolls. |
| TC-D13-S01 | Negative | Read-only | Every booking in a Draft or Reviewed payroll is Completed. |
| TC-D13-S02 | Negative | Read-only | No unpaid booking in a Draft or Reviewed payroll has an open dispute, unimplemented money action, or pending/approved refund. |
| TC-D13-S03 | Negative | Read-only | No live payroll lists a booking as `Unassigned (eligible for draft)`, so no payable booking is stranded. |
| TC-D13-S04 | Negative | Read-only | No payout row is still tied to a deleted payroll. |
| TC-D14-S01 | Negative | Read-only | Draft payrolls have no paid payouts, and Processed payrolls have no unpaid ones. |
| TC-D14-S02 | Negative | Read-only | Each payroll's stored total (the Net payout card) equals the sum of its bookings. |
| TC-D14-S03 | Negative | Reversible | A throwaway empty Draft cannot be marked reviewed. |
| TC-D14-S04 | Negative | Reversible | The same Draft cannot be processed, and the refusal is about the Draft status, not just because it is empty. |
| TC-D15-S03 | Negative | Reversible | No Manong can be paid from that Draft, refused for the same reason. |
| TC-D15-S04 | Negative | Only if broken | PR-1005 cannot be reopened. |
| TC-D15-S05 | Negative | Only if broken | PR-1005 cannot be processed again, as a whole or per Manong, and its payout records stay unchanged. |
| TC-D15-S06 | Negative | Only if broken | PR-1005 cannot be deleted. |
| TC-D15-S07 | Negative | Reversible | A new payroll over PR-1005's dates is refused. If one is created anyway, the case deletes it. |

The throwaway Draft is created once per run and deleted when the suite ends.

## Run

Install once (this now includes `requests` for the server suite):

```bash
source .venv/bin/activate
pip install -r tests/e2e/requirements.txt
```

Start the app with `npm run dev` in another terminal. The server suite reads `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` from `.env.local`.

**macOS / Linux**, from the repo root. These use the defaults above:

```bash
python3 -m robot -d tests/e2e/results/D13 tests/e2e/suites/D13_payroll_eligibility.robot
python3 -m robot -d tests/e2e/results/D14 tests/e2e/suites/D14_review_payroll_totals.robot
python3 -m robot -d tests/e2e/results/D13-D15-server tests/e2e/suites/D13_D15_payroll_server_rules.robot
```

D15 runs only when you name a payroll, and it pays that payroll out for good:

```bash
export D15_PAYROLL_CODE="PR-…"
python3 -m robot -d tests/e2e/results/D15 tests/e2e/suites/D15_process_aide_payout.robot
```

**PowerShell**: set variables with `$env:D15_PAYROLL_CODE = "PR-…"` and use `python` instead of `python3`.

Run options:

- **Headless:** add `--variable BROWSER:headlesschrome` before `-d`.
- **Read-only server checks:** add `--include readonly`. They are safe to run any time.

Review `log.html` in each results folder.

## Reading a failure

- **A D13 case fails on a single booking:** check whether that booking or its ticket changed since 8 Dec. If it did, update the variable. If it didn't, the rule broke.
- **TC-D13-08 or TC-D13-S03 fails:** a payable booking was cleared after its period's payroll was reviewed, so no payroll can pay it. This is a gap in the current design, not a broken test.
- **A server case says "The server allowed this":** that rule is enforced only by the screen. Anyone calling the database function directly can break it.
- **A failed "Only if broken" case:** it may have changed its fixture. Check PR-1005 before the next run.
