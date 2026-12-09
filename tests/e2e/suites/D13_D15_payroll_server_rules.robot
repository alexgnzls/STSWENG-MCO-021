*** Settings ***
Documentation     D13-D15 rules checked directly on the QA server, without the browser.
...               The screen hides actions it does not allow; these cases call the database functions
...               anyway to prove the server itself refuses them, and scan all payroll data for bookings
...               that were paid twice, should never have been paid, or can no longer be paid.
...               "readonly" cases only read. "reversible" cases use a throwaway empty draft that is
...               deleted at the end. "destructive" cases change data only if the rule they test is missing.
...               See tests/test-cases/D13-D15_payroll.md for the fixtures.
Resource          ../resources/common.robot
Library           ../resources/PayrollServer.py
Suite Setup       Sign In To QA Server    ${VALID_USER}    ${VALID_PASS}
Suite Teardown    Remove Test Draft
Test Tags         server

*** Variables ***
${COMPLETED_STATUS}     %{BOOKING_COMPLETED_STATUS=completed}
${PROCESSED_PAYROLL}    %{SERVER_PROCESSED_PAYROLL_CODE=PR-1005-20261208}
${EMPTY_START}          %{SERVER_EMPTY_START_DATE=2031-02-01}
${EMPTY_END}            %{SERVER_EMPTY_END_DATE=2031-02-15}
${NO_MANONG}            00000000-0000-0000-0000-000000000000
${DRAFT_ID}             ${EMPTY}

*** Test Cases ***
TC-D15-S01 No Booking Is Paid Twice
    [Tags]    D15    readonly
    ${problems}=    Bookings Paid More Than Once
    No Problems Should Be Found    ${problems}    Bookings paid more than once

TC-D15-S02 No Booking Is Listed In Two Payrolls
    [Documentation]    The database creates one payout row per booking, so a second row means a second payment.
    [Tags]    D15    readonly
    ${problems}=    Bookings Listed More Than Once
    No Problems Should Be Found    ${problems}    Bookings listed more than once across live payrolls

TC-D13-S01 Open Payrolls Only Hold Completed Bookings
    [Tags]    D13    readonly
    ${problems}=    Unfinished Bookings In Open Payrolls    ${COMPLETED_STATUS}
    No Problems Should Be Found    ${problems}    Bookings that are not ${COMPLETED_STATUS} but are queued for payment

TC-D13-S02 Open Payrolls Hold No Disputed Bookings
    [Documentation]    A dispute, an unimplemented ticket action or a pending/approved refund must pull the
    ...                booking out of any Draft or Reviewed payroll until it is settled.
    [Tags]    D13    readonly
    ${problems}=    Disputed Bookings In Open Payrolls
    No Problems Should Be Found    ${problems}    Disputed bookings still queued for payment

TC-D13-S03 No Payable Booking Is Stranded
    [Documentation]    A cleared booking only rejoins a Draft payroll that covers its date. If that period's
    ...                payroll is already Reviewed or Processed, the booking shows as
    ...                "Unassigned (eligible for draft)" and nothing will ever pay it.
    [Tags]    D13    readonly
    ${problems}=    Stranded Payable Bookings
    No Problems Should Be Found    ${problems}    Payable bookings that no payroll can pick up

TC-D13-S04 Deleted Payrolls Hold No Bookings
    [Documentation]    Deleting a payroll must hand its bookings back so a new payroll can include them.
    [Tags]    D13    readonly
    ${problems}=    Bookings In Deleted Payrolls
    No Problems Should Be Found    ${problems}    Bookings stuck in deleted payrolls

TC-D14-S01 Payout States Match The Payroll Status
    [Tags]    D14    D15    readonly
    ${problems}=    Payouts That Do Not Match Payroll Status
    No Problems Should Be Found    ${problems}    Payouts whose state does not fit their payroll

TC-D14-S02 Each Payroll's Stored Total Matches Its Bookings
    [Documentation]    The Net payout card shows the payroll's stored total, while the other cards are
    ...                added up from its bookings. If they differ, the review screen will not add up.
    [Tags]    D14    readonly
    ${problems}=    Payroll Totals That Do Not Match Their Bookings
    No Problems Should Be Found    ${problems}    Payrolls whose stored total differs from their bookings

TC-D14-S03 An Empty Draft Cannot Be Marked Reviewed
    [Tags]    D14    negative    reversible
    ${draft}=    Test Draft Id
    ${result}=    Call Payroll Function    adm_review_payroll    param_payroll_id=${draft}    param_action=review
    Result Should Be Refused    ${result}    marking an empty draft as reviewed
    Draft Should Still Be Draft    ${draft}

TC-D14-S04 A Draft Payroll Cannot Be Processed
    [Tags]    D14    negative    reversible
    ${draft}=    Test Draft Id
    ${result}=    Call Payroll Function    adm_process_payroll
    ...    param_payroll_id=${draft}    param_reference_number=QA-SERVER-DRAFT
    Result Should Be Refused    ${result}    processing a payroll that is still Draft
    Refusal Should Be About The Draft Status    ${result}
    Draft Should Still Be Draft    ${draft}

TC-D15-S03 A Manong Cannot Be Paid Before Review
    [Tags]    D15    negative    reversible
    ${draft}=    Test Draft Id
    ${result}=    Call Payroll Function    adm_process_aide_payout
    ...    param_payroll_id=${draft}    param_aide_id=${NO_MANONG}    param_reference_number=QA-SERVER-DRAFT
    Result Should Be Refused    ${result}    paying a Manong while the payroll is still Draft
    Refusal Should Be About The Draft Status    ${result}
    Draft Should Still Be Draft    ${draft}

TC-D15-S04 A Processed Payroll Cannot Be Reopened
    [Tags]    D15    negative    destructive
    Skip If    not $PROCESSED_PAYROLL    Set SERVER_PROCESSED_PAYROLL_CODE to a Processed payroll.
    Payroll Status Should Be On Server    ${PROCESSED_PAYROLL}    processed
    ${payroll}=    Get Payroll    ${PROCESSED_PAYROLL}
    ${result}=    Call Payroll Function    adm_review_payroll
    ...    param_payroll_id=${payroll}[payroll_id]    param_action=reopen
    Result Should Be Refused    ${result}    reopening ${PROCESSED_PAYROLL} after it was processed
    Payroll Status Should Be On Server    ${PROCESSED_PAYROLL}    processed

TC-D15-S05 A Processed Payroll Cannot Be Paid Again
    [Tags]    D15    negative    destructive
    Skip If    not $PROCESSED_PAYROLL    Set SERVER_PROCESSED_PAYROLL_CODE to a Processed payroll.
    Payroll Status Should Be On Server    ${PROCESSED_PAYROLL}    processed
    ${payroll}=    Get Payroll    ${PROCESSED_PAYROLL}
    ${before}=    Payout Snapshot    ${payroll}[payroll_id]
    ${whole}=    Call Payroll Function    adm_process_payroll
    ...    param_payroll_id=${payroll}[payroll_id]    param_reference_number=QA-SERVER-AGAIN
    Result Should Be Refused    ${whole}    processing ${PROCESSED_PAYROLL} a second time
    ${manong}=    First Manong In Payroll    ${payroll}[payroll_id]
    ${single}=    Call Payroll Function    adm_process_aide_payout
    ...    param_payroll_id=${payroll}[payroll_id]    param_aide_id=${manong}    param_reference_number=QA-SERVER-AGAIN
    Result Should Be Refused    ${single}    paying a Manong of ${PROCESSED_PAYROLL} a second time
    ${after}=    Payout Snapshot    ${payroll}[payroll_id]
    Should Be Equal    ${after}    ${before}    msg=The refused calls still changed ${PROCESSED_PAYROLL}'s payout records.

TC-D15-S06 A Processed Payroll Cannot Be Deleted
    [Tags]    D15    negative    destructive
    Skip If    not $PROCESSED_PAYROLL    Set SERVER_PROCESSED_PAYROLL_CODE to a Processed payroll.
    Payroll Status Should Be On Server    ${PROCESSED_PAYROLL}    processed
    ${payroll}=    Get Payroll    ${PROCESSED_PAYROLL}
    ${result}=    Delete Payroll On Server    ${payroll}[payroll_id]
    Result Should Be Refused    ${result}    deleting ${PROCESSED_PAYROLL} after it was processed
    Payroll Status Should Be On Server    ${PROCESSED_PAYROLL}    processed

TC-D15-S07 No New Payroll Can Cover A Processed Period
    [Tags]    D15    negative    reversible
    Skip If    not $PROCESSED_PAYROLL    Set SERVER_PROCESSED_PAYROLL_CODE to a Processed payroll.
    ${payroll}=    Get Payroll    ${PROCESSED_PAYROLL}
    ${created}=    Create Payroll On Server    ${payroll}[start_date]    ${payroll}[end_date]    ${FALSE}
    IF    $created['ok'] and $created['payroll_id']
        Delete Payroll On Server    ${created}[payroll_id]
    END
    Result Should Be Refused    ${created}    creating a second payroll over ${PROCESSED_PAYROLL}'s dates

*** Keywords ***
No Problems Should Be Found
    [Arguments]    ${problems}    ${title}
    ${count}=    Get Length    ${problems}
    IF    ${count} > 0
        ${listing}=    Evaluate    "\\n".join($problems)
        Fail    ${title} (${count}):\n${listing}
    END

Test Draft Id
    [Documentation]    An empty Draft payroll over unused dates, created once and deleted when the suite ends.
    IF    not $DRAFT_ID
        ${created}=    Create Payroll On Server    ${EMPTY_START}    ${EMPTY_END}    ${FALSE}
        Should Be True    ${created}[ok] and $created['payroll_id']
        ...    msg=Could not create an empty draft for ${EMPTY_START} to ${EMPTY_END} (${created}[message]). Set SERVER_EMPTY_START_DATE and SERVER_EMPTY_END_DATE to unused dates.
        Set Suite Variable    ${DRAFT_ID}    ${created}[payroll_id]
    END
    RETURN    ${DRAFT_ID}

Draft Should Still Be Draft
    [Arguments]    ${payroll_id}
    ${payroll}=    Get Payroll By Id    ${payroll_id}
    Should Be Equal As Strings    ${payroll}[payroll_status]    draft    ignore_case=True
    ...    msg=The refused call still changed the draft's status to ${payroll}[payroll_status].

Refusal Should Be About The Draft Status
    [Documentation]    An empty draft is also refused for having no payouts; that would not prove the Draft rule.
    [Arguments]    ${result}
    Should Not Match Regexp    ${result}[message]    (?i)no (pending )?disbursements
    ...    msg=The server refused only because the draft is empty ("${result}[message]"), so the review-first rule was not tested.

Remove Test Draft
    IF    $DRAFT_ID
        ${result}=    Delete Payroll On Server    ${DRAFT_ID}
        IF    not ${result}[ok]    Log    Could not delete the test draft ${DRAFT_ID}: ${result}[message]    WARN
    END
