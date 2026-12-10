# D13–D15 — Payroll eligibility, review and payout

- **D13**: only completed, payable bookings appear in payroll.
- **D14**: totals are reviewed before a payroll is processed.
- **D15**: a processed Manong payout is locked and never paid again.

| Layer | File | Runs where |
| --- | --- | --- |
| Unit (Vitest) | `src/lib/payrollApi.test.js` | `npm test`, so every CI push |
| UI (Robot + Selenium) | `tests/e2e/suites/D13_payroll_eligibility.robot`, `D14_review_payroll_totals.robot`, `D15_process_aide_payout.robot` | Locally against the QA backend |
| Manual | MT-D15-01 below | By hand, once |

The UI suites log in with the admin from `tests/e2e/resources/common.robot`. Shared payroll keywords live in `tests/e2e/resources/payroll.robot`.

## How the UI suites are kept simple

1. **They only use payrolls that already exist in QA.** No test creates or deletes a payroll.
2. **Expected values are written in the suite files.** There are no environment variables. If the QA data changes, edit the list at the top of the file.
3. **A test that changes something changes it back.** Only TC-D14-02 changes data, and it ends where it started.
4. **Anything that can't be undone is a manual test.** Confirming a real payout is MT-D15-01.

## The rules being tested

These come from the Supabase functions (`adm_get_payroll_exclusions`, `adm_review_payroll`, `adm_process_aide_payout`, `adm_process_payroll`, `adm_sync_disbursement_holds`).

- **Payable:** a booking is **Completed**, has a Manong, and has a **paid** (or partially refunded) payment.
- **Held out:** a booking stays out of payroll while it has a ticket that is **Open or In Review**, a resolved ticket whose money action (refund and deduct, charge and pay, pay aide) is **not carried out yet**, or a refund that is **pending or approved**.
- **Exclusion reasons** shown under "Excluded from this run" include `Booking cancelled` / `Booking declined`, `Not completed (<Status>)`, `Open dispute (TKT-…)`, `Unimplemented ticket action (TKT-…)`, `Pending refund (…)` and `Unassigned (eligible for draft)`.
- **Review:** only a Draft with at least one booking and no disputed booking can be marked Reviewed. "Return to draft" works only while nothing has been paid.
- **Payout:** only a Reviewed payroll can pay out. Paying the last pending Manong makes the payroll Processed. A Processed payroll cannot be edited, reopened or deleted.

## Test data (QA backend, 10 Dec 2026)

| Payroll | Status | Used by |
| --- | --- | --- |
| PR-1005-20261208 | Processed, Dec 4–7 2026: 5 paid bookings, 13 excluded | All D13 cases, TC-D14-01, TC-D14-04, TC-D15-01 |
| PR-1011-20261208 | Reviewed, Sep 3–Dec 3 2026: 3 Manongs, nothing paid | TC-D14-01, TC-D14-02, TC-D15-02, TC-D15-03, MT-D15-01 |
| PR-1004-20261208 | Draft, empty | TC-D14-03 |

D13's expected bookings in PR-1005:

| Group | Bookings |
| --- | --- |
| Paid | BK-1004-20261207, BK-1003-20261206, BK-1006-20261204, BK-1010-20261204, BK-1019-20261204 (BK-1004, BK-1006 and BK-1010 had complaints that were settled) |
| Cancelled | BK-1009-20261206, BK-1015-20261206 |
| Not completed | BK-1020-20261207 (Requested), BK-1013-20261207 (Confirmed), BK-1014-20261207 (Billing) |
| Open dispute | BK-1018-20261206, BK-1002-20261205 |
| Unsettled ticket action | BK-1022-20261206, BK-1011-20261205 |

**BK-1017-20261207** was an open dispute on 8 Dec. Its complaint was closed after that, and because PR-1005 is already Processed, no payroll can pay it now. TC-D13-07 fails on it until issue 1 (bookings that can never be paid) is fixed. That failure is the app bug, not the test.

**Shared QA data.** The support-case suites (D05–D07) work on the first Open tickets they find, and D07 resolves and closes one each run. If that ticket belongs to a booking in PR-1005's period, D13's lists go out of date: check the booking's reason on the page and move it to the right list.

The **Data** column below says what a case does to the QA data: **Read-only** only reads; **Reversible** changes something and puts it back.

## D13 — Only completed, payable bookings appear

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D13-01 | Positive | Read-only | Open PR-1005 and expand every Manong. Each paid booking is listed under a Manong, not under "Excluded from this run". This includes the bookings whose complaint was settled, so a settled complaint does not keep a booking out. |
| TC-D13-02 | Negative | Read-only | The cancelled bookings are not under any Manong. Each is excluded as `Booking cancelled` (or `declined`). |
| TC-D13-03 | Negative | Read-only | Requested, Confirmed and Billing bookings are excluded as `Not completed (<Status>)`. |
| TC-D13-04 | Negative | Read-only | Bookings with an Open or In Review ticket are excluded as `Open dispute (TKT-…)`. |
| TC-D13-05 | Negative | Read-only | Bookings with an unsettled ticket action or refund are excluded as `Unimplemented ticket action (TKT-…)` or `Pending refund (…)`. |
| TC-D13-06 | Edge | Read-only | Nothing is both paid and excluded or listed twice, every excluded booking has a reason, and the "N excluded" badge matches the list. |
| TC-D13-07 | Edge | Read-only | No booking is excluded as `Unassigned (eligible for draft)`. On a Processed payroll that reason would mean a payable booking can no longer be paid. |

## D14 — Review totals before processing

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D14-01 | Positive | Read-only | On PR-1011 and PR-1005, Gross + Commission + Adjustments = Net payout. The Manong rows add up to each card, each Manong's bookings add up to their Final Payout, and the "N bookings" hint matches. |
| TC-D14-02 | Positive | Reversible | Return PR-1011 to Draft: "Reviewed by" disappears and the totals stay the same. While it is a Draft, "Mark as reviewed" is disabled until "I checked the totals" is ticked, there is no "Process payroll", and no "Mark processed" can be used. Tick the box and mark it reviewed: the status is Reviewed again, "Reviewed by <admin>" shows, and the totals are unchanged. If the test stops halfway, its cleanup marks PR-1011 Reviewed again. |
| TC-D14-03 | Negative | Read-only | On the empty Draft PR-1004, the checkbox and "Mark as reviewed" are disabled ("Add eligible disbursements before reviewing"). |
| TC-D14-04 | Negative | Read-only | Processed PR-1005 shows "Finalized & locked" and has no "Mark as reviewed", "Return to draft" or "Delete draft". |

## D15 — Mark a Manong's payout processed

| Case | Type | Data | Steps and expected results |
| --- | --- | --- | --- |
| TC-D15-01 | Negative | Read-only | On Processed PR-1005, every Manong shows Processed and Locked, there is no "Mark processed" or "Process payroll", and the hint under "Manongs paid" reads "N of N processed". |
| TC-D15-02 | Positive | Read-only | On Reviewed PR-1011, every Manong is Pending with a usable "Mark processed", "Process payroll" is available, and the hint under "Manongs in payroll" reads "0 of N processed". |
| TC-D15-03 | Negative | Read-only | On PR-1011, open "Mark processed" for the first Manong. The dialog quotes their Final Payout. Type a reference and Cancel. After a reload the payout is still Pending, the reference is not shown, and the button still works. |

That a Draft payroll cannot be paid out is checked inside TC-D14-02, while PR-1011 is a Draft.

### MT-D15-01 — Confirm a payout (manual, once)

Confirming a payout cannot be undone, so it is not automated. Do this **after** the automated suites have run, because it uses up PR-1011.

1. Open PR-1011 (Reviewed). Click "Mark processed" for one Manong.
2. Check that the dialog quotes that Manong's Final Payout. Enter a reference such as `QA-D15-MANUAL-01` and click "Confirm Processed".
3. **Expected:** that Manong shows Processed, the reference and Locked. The other Manongs stay Pending. "Return to draft" is disabled ("Cannot return to draft once an aide payout has been processed").
4. Click "Process payroll", enter a second reference and confirm.
5. **Expected:** the status becomes Processed with "Finalized & locked". Every row is Locked, the first Manong keeps their own reference, and Net payout is unchanged.
6. Take screenshots of steps 3 and 5 for the test record.

After MT-D15-01, PR-1011 is Processed. TC-D14-02, TC-D15-02 and TC-D15-03 then need another Reviewed payroll with nothing paid: change `${REVIEWED_PAYROLL}` at the top of the D14 and D15 files.

## Run

Install once:

```bash
source .venv/bin/activate
pip install -r tests/e2e/requirements.txt
```

Start the app with `npm run dev` in another terminal. Then, from the repo root:

```bash
python3 -m robot -d tests/e2e/results/D13-D15 tests/e2e/suites/D13_payroll_eligibility.robot tests/e2e/suites/D14_review_payroll_totals.robot tests/e2e/suites/D15_process_aide_payout.robot
```

Add `--variable BROWSER:headlesschrome` before `-d` to run without a browser window. On Windows use `python` instead of `python3`. Results are in `tests/e2e/results/D13-D15/log.html`.

Unit tests: `npx vitest run src/lib/payrollApi.test.js`.

## Reading a failure

- **A D13 case fails on some bookings:** every booking in the list is checked, so the message lists all the ones that are wrong. Check whether those bookings or their tickets changed since 10 Dec. If it did, update its list in the D13 file. If it didn't, the rule broke.
- **TC-D13-07 fails:** a payable booking was cleared after its period's payroll was reviewed, so no payroll can pay it. This is a gap in the current design, not a broken test.
- **TC-D14-02 fails at its first step:** PR-1011 is not Reviewed. Its cleanup marks it Reviewed again, so the next run should pass. If PR-1011 is Processed (after MT-D15-01), point `${REVIEWED_PAYROLL}` at another Reviewed payroll.
