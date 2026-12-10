*** Settings ***
Documentation     D13: only completed, payable bookings appear in a payroll. Cancelled and unresolved
...               bookings are left out and listed under "Excluded from this run" with the reason.
...               Checks PR-1005-20261208 on the QA backend (Processed, Dec 4-7 2026), and TC-D13-07 also
...               opens the later payroll that took BK-1017. Only reads.
...               The booking lists below are what that payroll held on 10 Dec 2026. If a booking or
...               its ticket in that period changes, update the list it belongs to.
Resource          ../resources/payroll.robot
Suite Setup       Open Payroll Page
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page
Test Tags         D13    readonly

*** Variables ***
${PAYROLL}                       PR-1005-20261208
@{SHOULD_BE_PAID}                BK-1004-20261207    BK-1003-20261206    BK-1006-20261204    BK-1010-20261204    BK-1019-20261204
@{CANCELLED_BOOKINGS}            BK-1009-20261206    BK-1015-20261206
@{NOT_COMPLETED_BOOKINGS}        BK-1020-20261207    BK-1013-20261207    BK-1014-20261207
@{OPEN_DISPUTE_BOOKINGS}         BK-1018-20261206    BK-1002-20261205
@{UNSETTLED_ACTION_BOOKINGS}     BK-1022-20261206    BK-1011-20261205
# Reason texts written by the database function adm_get_payroll_exclusions.
${CANCELLED_REASON}              ^Booking (cancelled|declined)$
${NOT_COMPLETED_REASON}          ^Not completed \\(.+\\)$
${DISPUTE_REASON}                ^Open dispute \\(TKT-[^)]+\\)$
${UNSETTLED_REASON}              ^(Unimplemented ticket action \\(TKT-[^)]+\\)|Pending refund \\([^)]+\\))$
# BK-1017's complaint was settled after PR-1005 was processed, so it moves to the next payroll created.
${LATE_SETTLED_BOOKING}          BK-1017-20261207

*** Test Cases ***
TC-D13-01 Completed Paid Bookings Are In The Payroll
    [Documentation]    Completed bookings with a recorded payment and nothing holding them back are paid.
    ...                This includes bookings whose complaint was settled: BK-1004, BK-1006 and BK-1010.
    [Tags]    positive
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    ${excluded}=    Read Excluded Bookings
    FOR    ${booking}    IN    @{SHOULD_BE_PAID}
        Run Keyword And Continue On Failure    List Should Contain Value    ${paid}    ${booking}
        ...    msg=${booking} is completed and paid but is not listed in payroll ${PAYROLL}.
        Run Keyword And Continue On Failure    Dictionary Should Not Contain Key    ${excluded}    ${booking}
        ...    msg=${booking} is payable but was listed as excluded.
    END

TC-D13-02 Cancelled Bookings Are Excluded
    [Tags]    negative
    Bookings Should Be Excluded    ${CANCELLED_BOOKINGS}    ${CANCELLED_REASON}

TC-D13-03 Bookings That Are Not Completed Are Excluded
    [Documentation]    Requested, Confirmed and Billing bookings are not payable yet.
    [Tags]    negative
    Bookings Should Be Excluded    ${NOT_COMPLETED_BOOKINGS}    ${NOT_COMPLETED_REASON}

TC-D13-04 Bookings With An Open Dispute Are Excluded
    [Documentation]    A ticket that is Open or In Review holds the booking out of payroll.
    [Tags]    negative
    Bookings Should Be Excluded    ${OPEN_DISPUTE_BOOKINGS}    ${DISPUTE_REASON}

TC-D13-05 Bookings With An Unsettled Refund Or Ticket Action Are Excluded
    [Documentation]    A resolved ticket whose money action (refund and deduct, charge and pay, pay aide)
    ...                is not carried out yet, or a refund that is pending or approved, holds the booking out.
    [Tags]    negative
    Bookings Should Be Excluded    ${UNSETTLED_ACTION_BOOKINGS}    ${UNSETTLED_REASON}

TC-D13-06 The Excluded List Is Consistent
    [Documentation]    Nothing is both paid and excluded, nothing is listed twice, every entry gives a reason,
    ...                and the "N excluded" badge matches the list.
    [Tags]    edge
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    ${excluded}=    Read Excluded Bookings
    ${excluded_count}=    Get Length    ${excluded}
    ${listed}=    Get Element Count    xpath:${EXCLUDED_ITEMS}
    Should Be Equal As Integers    ${excluded_count}    ${listed}    msg=A booking appears more than once under "Excluded from this run".
    Element Text Should Be    xpath:${EXCLUDED_BADGE}    ${excluded_count} excluded
    ${both}=    Evaluate    sorted(set($paid) & set($excluded))
    Should Be Empty    ${both}    msg=These bookings are both paid and excluded: ${both}
    ${twice}=    Evaluate    sorted(code for code, n in collections.Counter($paid).items() if n > 1)    modules=collections
    Should Be Empty    ${twice}    msg=These bookings are listed more than once in the payroll: ${twice}
    ${blank}=    Evaluate    sorted(code for code, reason in $excluded.items() if not reason.strip())
    Should Be Empty    ${blank}    msg=These excluded bookings show no reason: ${blank}

TC-D13-07 A Booking Settled After Its Payroll Closed Moves To The Next Payroll
    [Documentation]    BK-1017 was held out of PR-1005 by a complaint that was settled after PR-1005 was processed.
    ...                It is not lost: PR-1005 shows which later payroll took it, and that payroll pays it.
    ...                Until a later payroll is created with "Auto-assign eligible disbursements" ticked, BK-1017
    ...                waits as "Unassigned (eligible for draft)" and this case fails.
    [Tags]    edge
    Select Payroll    ${PAYROLL}
    ${excluded}=    Read Excluded Bookings
    ${reason}=    Get From Dictionary    ${excluded}    ${LATE_SETTLED_BOOKING}    default=not under "Excluded from this run"
    ${moved_to}=    Get Regexp Matches    ${reason}    ^(?:Assigned to|Already paid in) (PR-[^ ]+)$    1
    Should Not Be Empty    ${moved_to}
    ...    msg=${LATE_SETTLED_BOOKING} has not moved to a later payroll; ${PAYROLL} shows "${reason}". Create the next payroll with "Auto-assign eligible disbursements" ticked.
    Select Payroll    ${moved_to}[0]
    ${paid}=    Read Paid Booking Codes
    List Should Contain Value    ${paid}    ${LATE_SETTLED_BOOKING}
    ...    msg=${LATE_SETTLED_BOOKING} is not listed in ${moved_to}[0], the payroll that ${PAYROLL} says took it.

*** Keywords ***
Bookings Should Be Excluded
    [Documentation]    Each booking is missing from the Manong rows and listed as excluded with a matching reason.
    ...                Every booking is checked, so one run reports all the bookings that are wrong.
    [Arguments]    ${bookings}    ${reason_pattern}
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    ${excluded}=    Read Excluded Bookings
    FOR    ${booking}    IN    @{bookings}
        Run Keyword And Continue On Failure    List Should Not Contain Value    ${paid}    ${booking}
        ...    msg=${booking} should not be paid, but it is listed in payroll ${PAYROLL}.
        ${reason}=    Get From Dictionary    ${excluded}    ${booking}    default=not under "Excluded from this run"
        Run Keyword And Continue On Failure    Should Match Regexp    ${reason}    ${reason_pattern}
        ...    msg=Unexpected reason for ${booking}: "${reason}"
    END
