"""Robot keyword library for checking D13-D15 payroll rules directly on the QA server.

It signs in the same way the app does (username -> login email -> Supabase password
sign-in) and then calls the payroll database functions and tables over Supabase's REST API.
The Supabase URL and anon key come from VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY
(set by CI), or from the repo's .env.local when you run the suites on your own machine.

The blocking rules mirror the database functions (adm_create_payroll, adm_review_payroll,
adm_process_aide_payout, adm_process_payroll, adm_sync_disbursement_holds):
a booking is held out of payroll while it has an open or in-review ticket, a ticket whose
money action is not implemented yet, or a refund that is pending or approved.

Passwords and access tokens are never written to the Robot log.
"""
import os
from collections import defaultdict
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path

import requests
from robot.api import logger
from robot.api.deco import keyword, library

TIMEZONE = "Asia/Manila"
PAGE_SIZE = 1000
OPEN_PAYROLL_STATUSES = {"draft", "pending"}
OPEN_TICKET_STATUSES = {"open", "review"}
MONEY_ACTIONS = {"refund_resident_deduct_aide", "charge_resident_pay_aide", "pay_aide_only"}
OPEN_REFUND_STATUSES = {"pending", "approved"}
STRANDED_REASON = "Unassigned (eligible for draft)"
STATUS_LABELS = {"draft": "Draft", "pending": "Reviewed", "processed": "Processed"}


def _money(value):
    return Decimal(str(value or 0)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _lower(value):
    return str(value or "").strip().lower()


@library(scope="SUITE", auto_keywords=False)
class PayrollServer:
    def __init__(self):
        self._base = None
        self._anon = None
        self._token = None
        self._session = requests.Session()

    # ------------------------------------------------------------------ setup

    def _load_config(self):
        values = dict(os.environ)
        repo_root = Path(__file__).resolve().parents[3]
        for env_file in (Path.cwd() / ".env.local", repo_root / ".env.local"):
            if env_file.is_file():
                for line in env_file.read_text(encoding="utf-8").splitlines():
                    line = line.strip()
                    if not line or line.startswith("#") or "=" not in line:
                        continue
                    name, value = line.split("=", 1)
                    values.setdefault(name.strip(), value.strip().strip('"').strip("'"))
                break
        url = values.get("VITE_SUPABASE_URL")
        key = values.get("VITE_SUPABASE_ANON_KEY")
        if not url or not key:
            raise AssertionError(
                "Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY (or keep them in .env.local) "
                "to run the server checks."
            )
        self._base = url.rstrip("/")
        self._anon = key

    def _headers(self, signed_in=True):
        token = self._token if signed_in else self._anon
        return {
            "apikey": self._anon,
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        }

    @keyword("Sign In To QA Server")
    def sign_in_to_qa_server(self, username, password):
        """Signs in as the given admin, the same way the login page does."""
        self._load_config()
        lookup = self._session.post(
            f"{self._base}/rest/v1/rpc/get_employee_login_email",
            json={"username": username},
            headers=self._headers(signed_in=False),
            timeout=30,
        )
        if lookup.status_code >= 300:
            raise AssertionError(f"Could not look up the login for {username} (HTTP {lookup.status_code}).")
        email = lookup.json()
        if isinstance(email, list):
            email = email[0] if email else None
        if isinstance(email, dict):
            email = next(iter(email.values()), None)
        if not email:
            raise AssertionError(f"No admin login was found for {username}.")
        token = self._session.post(
            f"{self._base}/auth/v1/token?grant_type=password",
            json={"email": email, "password": password},
            headers={"apikey": self._anon, "Content-Type": "application/json"},
            timeout=30,
        )
        if token.status_code >= 300:
            raise AssertionError(f"The QA server refused the sign-in for {username} (HTTP {token.status_code}).")
        self._token = token.json()["access_token"]
        logger.info(f"Signed in to the QA server as {username}.")

    def _require_sign_in(self):
        if not self._token:
            raise AssertionError("Call 'Sign In To QA Server' first.")

    # ------------------------------------------------------------ raw access

    @staticmethod
    def _result(response):
        try:
            body = response.json() if response.content else None
        except ValueError:
            body = response.text
        if response.status_code < 300:
            return {"ok": True, "status": response.status_code, "data": body, "code": None, "message": None}
        code = message = None
        if isinstance(body, dict):
            code = body.get("code")
            message = body.get("message") or body.get("msg") or body.get("error_description") or body.get("error")
        return {"ok": False, "status": response.status_code, "data": None, "code": code, "message": message or str(body)}

    @keyword("Call Payroll Function")
    def call_payroll_function(self, name, **params):
        """Calls a database function and returns ok/status/data/code/message without failing.

        Fails only when the server could not run the function at all (unknown function,
        wrong parameter names, expired sign-in), so a missing function never passes as a refusal.
        """
        self._require_sign_in()
        response = self._session.post(
            f"{self._base}/rest/v1/rpc/{name}", json=params, headers=self._headers(), timeout=60
        )
        result = self._result(response)
        if not result["ok"] and (str(result["code"] or "").startswith("PGRST") or result["status"] == 401):
            raise AssertionError(f"The server could not run {name}: {result['code']} {result['message']}")
        outcome = "OK" if result["ok"] else f"refused ({result['code']}: {result['message']})"
        logger.info(f"{name}({params}) -> HTTP {result['status']} {outcome}")
        return result

    def _select(self, table, select, filters=None):
        self._require_sign_in()
        rows, offset = [], 0
        while True:
            params = {"select": select, "limit": PAGE_SIZE, "offset": offset}
            params.update(filters or {})
            response = self._session.get(
                f"{self._base}/rest/v1/{table}", params=params, headers=self._headers(), timeout=60
            )
            result = self._result(response)
            if not result["ok"]:
                raise AssertionError(f"Could not read {table}: {result['code']} {result['message']}")
            page = result["data"] or []
            rows.extend(page)
            if len(page) < PAGE_SIZE:
                return rows
            offset += PAGE_SIZE

    # -------------------------------------------------------------- payrolls

    _PAYROLL_COLUMNS = "payroll_id,payroll_code,payroll_status,start_date,end_date,total_payment,deletion_date"

    def _all_payrolls(self):
        return self._select("adm_payrolls", self._PAYROLL_COLUMNS)

    def _live_payrolls(self):
        return {p["payroll_id"]: p for p in self._all_payrolls() if not p.get("deletion_date")}

    @keyword("Get Payroll")
    def get_payroll(self, code):
        """Returns the payroll with this code (deleted or not) as a dictionary."""
        rows = self._select("adm_payrolls", self._PAYROLL_COLUMNS, {"payroll_code": f"eq.{code}"})
        if not rows:
            raise AssertionError(f"Payroll {code} was not found on the QA server.")
        return rows[0]

    @keyword("Get Payroll By Id")
    def get_payroll_by_id(self, payroll_id):
        rows = self._select("adm_payrolls", self._PAYROLL_COLUMNS, {"payroll_id": f"eq.{payroll_id}"})
        if not rows:
            raise AssertionError(f"Payroll {payroll_id} was not found on the QA server.")
        return rows[0]

    @keyword("Payroll Status Should Be On Server")
    def payroll_status_should_be_on_server(self, code, expected):
        """Checks the stored status (draft, pending or processed) and that it is not deleted."""
        payroll = self.get_payroll(code)
        if payroll.get("deletion_date"):
            raise AssertionError(f"Payroll {code} has been deleted.")
        actual = _lower(payroll.get("payroll_status"))
        if actual != expected.lower():
            raise AssertionError(f"Payroll {code} is '{actual}' on the server, expected '{expected}'.")

    @keyword("Get Payroll Disbursements")
    def get_payroll_disbursements(self, payroll_id):
        return self._select(
            "adm_disbursements",
            "disbursement_id,booking_id,aide_id,payroll_id,grand_total,processed_date,"
            "payment_reference_number,booking:usr_bookings(booking_code,status)",
            {"payroll_id": f"eq.{payroll_id}", "deletion_date": "is.null", "order": "creation_date.asc"},
        )

    @keyword("Payout Snapshot")
    def payout_snapshot(self, payroll_id):
        """Processed date and reference number of every payout in the payroll, for before/after checks."""
        return {
            d["disbursement_id"]: [d.get("processed_date"), d.get("payment_reference_number")]
            for d in self.get_payroll_disbursements(payroll_id)
        }

    @keyword("Manong Paid With Reference")
    def manong_paid_with_reference(self, payroll_id, reference):
        """Returns the aide_id whose payouts in this payroll carry the given reference number."""
        for d in self.get_payroll_disbursements(payroll_id):
            if d.get("payment_reference_number") == reference and d.get("aide_id"):
                return d["aide_id"]
        raise AssertionError(f"No payout in this payroll has the reference {reference}.")

    @keyword("First Manong In Payroll")
    def first_manong_in_payroll(self, payroll_id):
        for d in self.get_payroll_disbursements(payroll_id):
            if d.get("aide_id"):
                return d["aide_id"]
        raise AssertionError("This payroll has no payouts linked to a Manong.")

    @keyword("Create Payroll On Server")
    def create_payroll_on_server(self, start_date, end_date, auto_assign=False):
        """Creates a payroll and returns the call result with 'payroll_id' added when it worked."""
        if isinstance(auto_assign, str):
            auto_assign = auto_assign.strip().lower() in ("true", "yes", "1")
        result = self.call_payroll_function(
            "adm_create_payroll",
            param_start_date=start_date,
            param_end_date=end_date,
            param_auto_assign=bool(auto_assign),
            param_tz=TIMEZONE,
        )
        result["payroll_id"] = None
        if result["ok"]:
            data = result["data"]
            if isinstance(data, list):
                data = data[0] if data else None
            if isinstance(data, dict):
                result["payroll_id"] = data.get("payroll_id")
            elif isinstance(data, str):
                result["payroll_id"] = data
            if not result["payroll_id"]:
                matches = self._select(
                    "adm_payrolls",
                    "payroll_id",
                    {"start_date": f"eq.{start_date}", "end_date": f"eq.{end_date}", "deletion_date": "is.null"},
                )
                result["payroll_id"] = matches[0]["payroll_id"] if matches else None
        return result

    @keyword("Delete Payroll On Server")
    def delete_payroll_on_server(self, payroll_id):
        return self.call_payroll_function(
            "adm_soft_delete", param_table_name="adm_payrolls", param_entry_id=payroll_id
        )

    @keyword("Result Should Be Refused")
    def result_should_be_refused(self, result, action):
        """Fails if the server allowed the action, or only blocked it with a permission error."""
        if result["ok"]:
            raise AssertionError(f"The server allowed this: {action}.")
        if str(result.get("code")) == "42501":
            raise AssertionError(
                f"The QA admin got a permission error, so this rule could not be tested ({action}): {result['message']}"
            )
        logger.info(f"Refused as expected ({action}): {result['code']} {result['message']}")

    # ------------------------------------------------------ data-wide checks

    def _linked_disbursements(self):
        return self._select(
            "adm_disbursements",
            "disbursement_id,booking_id,aide_id,payroll_id,grand_total,processed_date,"
            "booking:usr_bookings(booking_code,status)",
            {"payroll_id": "not.is.null", "deletion_date": "is.null", "order": "creation_date.asc"},
        )

    def _holds(self):
        """booking_id -> why that booking is held out of payroll, using the database's own rules."""
        holds = {}
        tickets = self._select(
            "adm_tickets",
            "ticket_code,booking_id,ticket_status,is_implemented,action_needed",
            {"deletion_date": "is.null", "booking_id": "not.is.null"},
        )
        for t in tickets:
            if _lower(t.get("ticket_status")) in OPEN_TICKET_STATUSES:
                holds.setdefault(t["booking_id"], f"open dispute {t.get('ticket_code')}")
            elif not t.get("is_implemented") and _lower(t.get("action_needed")) in MONEY_ACTIONS:
                holds.setdefault(t["booking_id"], f"unimplemented ticket action {t.get('ticket_code')}")
        refunds = self._select(
            "adm_refunds",
            "refund_code,booking_id,refund_status",
            {"deletion_date": "is.null", "booking_id": "not.is.null"},
        )
        for r in refunds:
            if _lower(r.get("refund_status")) in OPEN_REFUND_STATUSES:
                holds.setdefault(r["booking_id"], f"{_lower(r.get('refund_status'))} refund {r.get('refund_code')}")
        return holds

    @staticmethod
    def _booking_label(disbursement):
        booking = disbursement.get("booking") or {}
        return booking.get("booking_code") or str(disbursement.get("booking_id"))[:8]

    @staticmethod
    def _payroll_label(payrolls, payroll_id):
        payroll = payrolls.get(payroll_id)
        return payroll.get("payroll_code") if payroll else f"{str(payroll_id)[:8]} (deleted or hidden)"

    @keyword("Bookings Paid More Than Once")
    def bookings_paid_more_than_once(self):
        """Bookings with more than one processed payout, in any payroll (D15)."""
        payrolls = {p["payroll_id"]: p for p in self._all_payrolls()}
        paid = defaultdict(list)
        for d in self._linked_disbursements():
            if d.get("processed_date"):
                paid[d["booking_id"]].append(d)
        problems = [
            f"{self._booking_label(items[0])} was paid {len(items)} times "
            f"({', '.join(self._payroll_label(payrolls, i['payroll_id']) for i in items)})"
            for items in paid.values()
            if len(items) > 1
        ]
        logger.info(f"Checked {len(paid)} paid bookings.")
        return problems

    @keyword("Bookings Listed More Than Once")
    def bookings_listed_more_than_once(self):
        """Bookings that appear more than once across live payrolls, paid or not (D15)."""
        live = self._live_payrolls()
        seen = defaultdict(list)
        for d in self._linked_disbursements():
            if d["payroll_id"] in live:
                seen[d["booking_id"]].append(d)
        problems = [
            f"{self._booking_label(items[0])} is in "
            f"{', '.join(self._payroll_label(live, i['payroll_id']) for i in items)}"
            for items in seen.values()
            if len(items) > 1
        ]
        logger.info(f"Checked {len(seen)} bookings across {len(live)} live payrolls.")
        return problems

    @keyword("Unfinished Bookings In Open Payrolls")
    def unfinished_bookings_in_open_payrolls(self, completed_status="completed"):
        """Bookings in Draft or Reviewed payrolls whose status is not completed (D13)."""
        live = self._live_payrolls()
        open_ids = {pid for pid, p in live.items() if _lower(p.get("payroll_status")) in OPEN_PAYROLL_STATUSES}
        problems, checked = [], 0
        for d in self._linked_disbursements():
            if d["payroll_id"] not in open_ids:
                continue
            checked += 1
            status = (d.get("booking") or {}).get("status")
            if _lower(status) != completed_status.lower():
                problems.append(
                    f"{self._booking_label(d)} in {self._payroll_label(live, d['payroll_id'])} has status '{status}'"
                )
        logger.info(f"Checked {checked} bookings in {len(open_ids)} Draft or Reviewed payrolls.")
        return problems

    @keyword("Disputed Bookings In Open Payrolls")
    def disputed_bookings_in_open_payrolls(self):
        """Unpaid bookings in Draft or Reviewed payrolls that are still held by a ticket or refund (D13)."""
        live = self._live_payrolls()
        open_ids = {pid for pid, p in live.items() if _lower(p.get("payroll_status")) in OPEN_PAYROLL_STATUSES}
        holds = self._holds()
        problems, checked = [], 0
        for d in self._linked_disbursements():
            if d["payroll_id"] not in open_ids or d.get("processed_date"):
                continue
            checked += 1
            if d["booking_id"] in holds:
                problems.append(
                    f"{self._booking_label(d)} is in {self._payroll_label(live, d['payroll_id'])} "
                    f"despite an {holds[d['booking_id']]}"
                )
        logger.info(f"Checked {checked} unpaid bookings against {len(holds)} held bookings.")
        return problems

    @keyword("Stranded Payable Bookings")
    def stranded_payable_bookings(self):
        """Payable bookings that sit in a payroll's period but in no payroll (D13).

        The exclusions function labels them 'Unassigned (eligible for draft)'. Once that period's
        payroll is Reviewed or Processed, nothing can pick them up again, so the Manong is never paid.
        """
        live = self._live_payrolls()
        problems = []
        for payroll_id, payroll in live.items():
            result = self.call_payroll_function(
                "adm_get_payroll_exclusions", param_payroll_id=payroll_id, param_timezone=TIMEZONE
            )
            if not result["ok"]:
                problems.append(f"{payroll['payroll_code']}: excluded bookings could not be loaded ({result['message']})")
                continue
            status = STATUS_LABELS.get(_lower(payroll.get("payroll_status")), payroll.get("payroll_status"))
            for item in result["data"] or []:
                if str(item.get("exclusion_remarks") or "").strip() == STRANDED_REASON:
                    problems.append(
                        f"{item.get('booking_code')} is payable but in no payroll; it falls in "
                        f"{payroll['payroll_code']} ({status})"
                    )
        logger.info(f"Checked the excluded bookings of {len(live)} live payrolls.")
        return problems

    @keyword("Bookings In Deleted Payrolls")
    def bookings_in_deleted_payrolls(self):
        """Bookings still tied to a deleted payroll, which would keep them out of every future run (D13)."""
        payrolls = {p["payroll_id"]: p for p in self._all_payrolls()}
        problems = []
        for d in self._linked_disbursements():
            payroll = payrolls.get(d["payroll_id"])
            if payroll is None or payroll.get("deletion_date"):
                problems.append(f"{self._booking_label(d)} is still tied to deleted payroll {self._payroll_label(payrolls, d['payroll_id'])}")
        return problems

    @keyword("Payouts That Do Not Match Payroll Status")
    def payouts_that_do_not_match_payroll_status(self):
        """Processed payouts in Draft payrolls, or pending payouts in Processed payrolls (D14, D15)."""
        live = self._live_payrolls()
        problems = []
        for d in self._linked_disbursements():
            payroll = live.get(d["payroll_id"])
            if not payroll:
                continue
            status = _lower(payroll.get("payroll_status"))
            if status == "draft" and d.get("processed_date"):
                problems.append(f"{self._booking_label(d)} was paid while {payroll['payroll_code']} is still Draft")
            if status == "processed" and not d.get("processed_date"):
                problems.append(f"{self._booking_label(d)} is unpaid although {payroll['payroll_code']} is Processed")
        return problems

    @keyword("Payroll Totals That Do Not Match Their Bookings")
    def payroll_totals_that_do_not_match_their_bookings(self):
        """Payrolls whose stored total (shown as Net payout) differs from the sum of their bookings (D14)."""
        live = self._live_payrolls()
        sums = defaultdict(Decimal)
        for d in self._linked_disbursements():
            if d["payroll_id"] in live:
                sums[d["payroll_id"]] += _money(d.get("grand_total"))
        problems = []
        for payroll_id, payroll in live.items():
            stored = _money(payroll.get("total_payment"))
            actual = _money(sums[payroll_id])
            if stored != actual:
                problems.append(
                    f"{payroll['payroll_code']} ({payroll.get('payroll_status')}): stored total {stored} "
                    f"but its bookings add up to {actual}"
                )
        logger.info(f"Checked the totals of {len(live)} live payrolls.")
        return problems
