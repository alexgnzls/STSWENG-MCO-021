*** Settings ***
Documentation     D13: only completed, payable bookings appear in a payroll; cancelled or unresolved
...               bookings are left out and listed under "Excluded from this run" with the reason.
...               Defaults point at PR-1005-20261208 on the QA backend (Processed, Dec 4-7 2026), which has
...               paid bookings and excluded bookings for every reason. Every case only reads.
...               The exclusion list is worked out live, so if a ticket or booking in that period changes,
...               update the matching D13_* variable.
Resource          ../resources/payroll.robot
Suite Setup       Start Eligibility Run
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page
Test Tags         D13    readonly

*** Variables ***
${DEFAULT_PAYROLL}               PR-1005-20261208
${PAYROLL}                       %{D13_PAYROLL_CODE=PR-1005-20261208}
${PAID_BOOKINGS}                 %{D13_PAID_BOOKINGS=}
${CANCELLED_BOOKINGS}            %{D13_CANCELLED_BOOKINGS=}
${NOT_COMPLETED_BOOKINGS}        %{D13_NOT_COMPLETED_BOOKINGS=}
${OPEN_DISPUTE_BOOKINGS}         %{D13_OPEN_DISPUTE_BOOKINGS=}
${UNSETTLED_ACTION_BOOKINGS}     %{D13_UNSETTLED_ACTION_BOOKINGS=}
${RESOLVED_COMPLAINT_BOOKINGS}   %{D13_RESOLVED_COMPLAINT_BOOKINGS=}
# What PR-1005-20261208 held on the QA backend on 8 Dec 2026. These fill any list left empty,
# but only when the suite runs on that payroll, because the bookings belong to its period.
&{DEFAULT_BOOKINGS}    paid=BK-1004-20261207,BK-1003-20261206,BK-1006-20261204,BK-1010-20261204,BK-1019-20261204
...    cancelled=BK-1009-20261206,BK-1015-20261206
...    not_completed=BK-1020-20261207,BK-1013-20261207,BK-1014-20261207
...    open_dispute=BK-1017-20261207,BK-1002-20261205
...    unsettled_action=BK-1022-20261206,BK-1011-20261205
...    resolved_complaint=BK-1004-20261207,BK-1010-20261204,BK-1006-20261204
# Reason texts written by adm_get_payroll_exclusions.
${CANCELLED_REASON}      ^Booking (cancelled|declined)$
${NOT_COMPLETED_REASON}  ^Not completed \\(.+\\)$
${DISPUTE_REASON}        ^Open dispute \\(TKT-[^)]+\\)$
${UNSETTLED_REASON}      ^(Unimplemented ticket action \\(TKT-[^)]+\\)|Pending refund \\([^)]+\\))$
${STRANDED_REASON}       Unassigned (eligible for draft)

*** Test Cases ***
TC-D13-01 Completed Paid Bookings Are In The Payroll
    [Documentation]    Completed bookings with a recorded payment and no open dispute are paid.
    [Tags]    positive
    Skip If    not $PAID_BOOKINGS    Set D13_PAID_BOOKINGS to booking codes that ${PAYROLL} should pay.
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    ${excluded}=    Read Excluded Bookings
    @{expected}=    Split Codes    ${PAID_BOOKINGS}
    FOR    ${booking}    IN    @{expected}
        List Should Contain Value    ${paid}    ${booking}
        ...    msg=${booking} is completed and paid but is not listed in payroll ${PAYROLL}.
        Dictionary Should Not Contain Key    ${excluded}    ${booking}
        ...    msg=${booking} is payable but was listed as excluded.
    END

TC-D13-02 Cancelled Bookings Are Excluded
    [Tags]    negative
    Bookings Should Be Excluded For    ${CANCELLED_BOOKINGS}    ${CANCELLED_REASON}    D13_CANCELLED_BOOKINGS

TC-D13-03 Bookings That Are Not Completed Are Excluded
    [Documentation]    Requested, Confirmed and Billing bookings are not payable yet.
    [Tags]    negative
    Bookings Should Be Excluded For    ${NOT_COMPLETED_BOOKINGS}    ${NOT_COMPLETED_REASON}    D13_NOT_COMPLETED_BOOKINGS

TC-D13-04 Bookings With An Open Dispute Are Excluded
    [Documentation]    A ticket that is Open or In Review holds the booking out of payroll.
    [Tags]    negative
    Bookings Should Be Excluded For    ${OPEN_DISPUTE_BOOKINGS}    ${DISPUTE_REASON}    D13_OPEN_DISPUTE_BOOKINGS

TC-D13-05 Bookings With An Unsettled Refund Or Ticket Action Are Excluded
    [Documentation]    A resolved ticket whose money action (refund and deduct, charge and pay, pay aide)
    ...                is not implemented yet, or a refund that is pending or approved, holds the booking out.
    [Tags]    negative
    Bookings Should Be Excluded For    ${UNSETTLED_ACTION_BOOKINGS}    ${UNSETTLED_REASON}    D13_UNSETTLED_ACTION_BOOKINGS

TC-D13-06 Bookings Whose Complaint Was Resolved Are Paid
    [Documentation]    Once a ticket is Resolved or Closed and its money action is implemented, the booking is paid.
    [Tags]    edge
    Skip If    not $RESOLVED_COMPLAINT_BOOKINGS    Set D13_RESOLVED_COMPLAINT_BOOKINGS to settled bookings that ${PAYROLL} should pay.
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    @{expected}=    Split Codes    ${RESOLVED_COMPLAINT_BOOKINGS}
    FOR    ${booking}    IN    @{expected}
        List Should Contain Value    ${paid}    ${booking}
        ...    msg=${booking}'s complaint is settled, so it should be paid in ${PAYROLL}.
    END

TC-D13-07 The Excluded List Is Consistent
    [Documentation]    Works on any payroll: nothing is both paid and excluded, nothing is listed twice,
    ...                every entry gives a reason, and the "N excluded" badge matches the list.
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

TC-D13-08 No Payable Booking Is Stranded
    [Documentation]    "Unassigned (eligible for draft)" means a payable booking in this period is in no payroll.
    ...                Once the payroll is Reviewed or Processed, nothing can pick that booking up again.
    [Tags]    edge
    Select Payroll    ${PAYROLL}
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    Skip If    $status == 'Draft'    A Draft payroll can still take these bookings in, so they are not stranded.
    ${excluded}=    Read Excluded Bookings
    ${stranded}=    Evaluate    sorted(code for code, reason in $excluded.items() if reason == '${STRANDED_REASON}')
    Should Be Empty    ${stranded}
    ...    msg=These payable bookings fall in ${PAYROLL}'s period but no payroll can pay them anymore: ${stranded}

*** Keywords ***
Start Eligibility Run
    [Documentation]    Logs in, and uses the PR-1005 booking lists when the suite runs on that payroll.
    Open Payroll Page
    IF    $PAYROLL != $DEFAULT_PAYROLL
        Log    D13 runs on ${PAYROLL}; booking cases need their D13_*_BOOKINGS variables for that payroll.    WARN
        RETURN
    END
    IF    not $PAID_BOOKINGS    Set Suite Variable    ${PAID_BOOKINGS}    ${DEFAULT_BOOKINGS}[paid]
    IF    not $CANCELLED_BOOKINGS    Set Suite Variable    ${CANCELLED_BOOKINGS}    ${DEFAULT_BOOKINGS}[cancelled]
    IF    not $NOT_COMPLETED_BOOKINGS    Set Suite Variable    ${NOT_COMPLETED_BOOKINGS}    ${DEFAULT_BOOKINGS}[not_completed]
    IF    not $OPEN_DISPUTE_BOOKINGS    Set Suite Variable    ${OPEN_DISPUTE_BOOKINGS}    ${DEFAULT_BOOKINGS}[open_dispute]
    IF    not $UNSETTLED_ACTION_BOOKINGS    Set Suite Variable    ${UNSETTLED_ACTION_BOOKINGS}    ${DEFAULT_BOOKINGS}[unsettled_action]
    IF    not $RESOLVED_COMPLAINT_BOOKINGS    Set Suite Variable    ${RESOLVED_COMPLAINT_BOOKINGS}    ${DEFAULT_BOOKINGS}[resolved_complaint]

Bookings Should Be Excluded For
    [Documentation]    Each listed booking is missing from the Manong rows and shows a reason matching the pattern.
    [Arguments]    ${codes}    ${reason_pattern}    ${variable}
    Skip If    not $codes    Set ${variable} to booking codes in ${PAYROLL}'s period to run this case.
    Select Payroll    ${PAYROLL}
    ${paid}=    Read Paid Booking Codes
    ${excluded}=    Read Excluded Bookings
    @{expected}=    Split Codes    ${codes}
    FOR    ${booking}    IN    @{expected}
        List Should Not Contain Value    ${paid}    ${booking}
        ...    msg=${booking} should not be paid, but it is listed in payroll ${PAYROLL}.
        Dictionary Should Contain Key    ${excluded}    ${booking}
        ...    msg=${booking} is missing from "Excluded from this run" in ${PAYROLL}.
        Log    ${booking}: ${excluded}[${booking}]
        Should Match Regexp    ${excluded}[${booking}]    ${reason_pattern}
        ...    msg=Unexpected reason for ${booking}: "${excluded}[${booking}]"
    END

Split Codes
    [Arguments]    ${text}
    @{codes}=    Evaluate    [code.strip() for code in $text.split(',') if code.strip()]
    RETURN    @{codes}
