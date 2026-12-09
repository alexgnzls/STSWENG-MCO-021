*** Settings ***
Documentation     D15: an aide (Manong) payout can be marked processed, after which it is locked and
...               can never be paid again. Also covers TC-D14-06 (no reopening after a payout).
...               Fixture: a FRESH payroll (Draft or Reviewed) with at least 2 Manongs and nothing
...               processed. The cases run in order as one payment run, and the run uses the payroll up:
...               give a new D15_PAYROLL_CODE every time. There is deliberately no default. On the QA
...               backend only PR-1011-20261208 qualifies right now, and it is also D14's review fixture.
Resource          ../resources/payroll.robot
Library           ../resources/PayrollServer.py
Suite Setup       Start Payment Run
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page
Test Tags         D15

*** Variables ***
${PAYROLL}          %{D15_PAYROLL_CODE=}
${FIRST_PAID}       ${FALSE}
${ALL_PAID}         ${FALSE}
# Set in Suite Setup:
${RUN_ID}           ${EMPTY}
${FIRST_REF}        ${EMPTY}
${PAYROLL_REF}      ${EMPTY}
${FIRST_NAME}       ${EMPTY}

*** Test Cases ***
TC-D15-01 Payouts Cannot Be Marked Processed Before Review
    [Tags]    negative
    Select Payroll    ${PAYROLL}
    Make Sure Payroll Is In Draft
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${button}=    Set Variable    xpath:(${MARK_BUTTONS})[${i}]
        Element Should Be Disabled    ${button}
        Element Attribute Value Should Be    ${button}    title    Review the payroll period first
    END
    Page Should Not Contain Element    xpath:${PROCESS_BUTTON}    message=A Draft payroll must not offer "Process payroll".

TC-D15-02 Cancelling The Confirmation Leaves The Payout Pending
    [Tags]    negative
    Select Payroll    ${PAYROLL}
    Make Sure Payroll Is Reviewed
    ${row}=    Aide Row    1
    ${name}=    Aide Name    ${row}
    Open Process Dialog For Row    ${row}
    Input Text    xpath:${PROCESS_DIALOG}//input[@type='text']    QA-D15-CANCELLED-${RUN_ID}
    Click Button    xpath:${PROCESS_DIALOG}//button[normalize-space()='Cancel']
    Wait Until Page Does Not Contain Element    xpath:${PROCESS_DIALOG}    timeout=5s
    Reset Payroll Page
    Select Payroll    ${PAYROLL}
    ${row}=    Aide Row Named    ${name}
    ${status}=    Payout Status Of    ${row}
    Should Be Equal    ${status}    Pending    msg=Cancelling changed ${name}'s payout to ${status}.
    Element Should Be Enabled    xpath:${row}/td[8]/button[normalize-space()='Mark processed']
    Element Should Not Contain    xpath:${row}/td[7]    QA-D15-CANCELLED-${RUN_ID}

TC-D15-03 One Manong's Payout Is Marked Processed And Locked
    [Tags]    positive    destructive
    Select Payroll    ${PAYROLL}
    Make Sure Payroll Is Reviewed
    ${manongs}=    Get Element Count    xpath:${AIDE_ROWS}
    ${row}=    Aide Row    1
    ${name}=    Aide Name    ${row}
    ${payout}=    Amount At    xpath:${row}/td[6]
    Open Process Dialog For Row    ${row}
    ${quoted}=    Dialog Amount
    Should Be Equal As Numbers    ${quoted}    ${payout}    precision=2
    ...    msg=The dialog quotes ${quoted} but ${name}'s Final Payout is ${payout}.
    Confirm Processing With Reference    ${FIRST_REF}
    Set Suite Variable    ${FIRST_PAID}    ${TRUE}
    Set Suite Variable    ${FIRST_NAME}    ${name}
    Manong Payout Should Be Locked    ${name}    ${FIRST_REF}
    Other Manongs Should Still Be Pending    ${name}
    ${hint}=    Metric Hint    Manongs paid
    Should Be Equal    ${hint}    1 of ${manongs} processed
    Reset Payroll Page
    Select Payroll    ${PAYROLL}
    Manong Payout Should Be Locked    ${name}    ${FIRST_REF}

TC-D14-06 Reopening Is Blocked After A Payout Is Processed
    [Tags]    D14    negative    server
    Skip If    not ${FIRST_PAID}    TC-D15-03 did not finish, so no payout has been processed.
    Select Payroll    ${PAYROLL}
    Payroll Status Should Be    ${PAYROLL}    Reviewed
    Element Should Be Disabled    xpath:${REOPEN_BUTTON}
    Element Attribute Value Should Be    xpath:${REOPEN_BUTTON}    title
    ...    Cannot return to draft once an aide payout has been processed
    ${record}=    Get Payroll    ${PAYROLL}
    ${result}=    Call Payroll Function    adm_review_payroll
    ...    param_payroll_id=${record}[payroll_id]    param_action=reopen
    Result Should Be Refused    ${result}    reopening ${PAYROLL} after a payout was processed
    Payroll Status Should Be On Server    ${PAYROLL}    pending

TC-D15-04 A Paid Manong Cannot Be Paid Again
    [Tags]    negative    server
    Skip If    not ${FIRST_PAID}    TC-D15-03 did not finish, so no payout has been processed.
    ${record}=    Get Payroll    ${PAYROLL}
    ${aide}=    Manong Paid With Reference    ${record}[payroll_id]    ${FIRST_REF}
    ${before}=    Payout Snapshot    ${record}[payroll_id]
    ${result}=    Call Payroll Function    adm_process_aide_payout
    ...    param_payroll_id=${record}[payroll_id]    param_aide_id=${aide}    param_reference_number=QA-D15-AGAIN-${RUN_ID}
    Result Should Be Refused    ${result}    paying ${FIRST_NAME} a second time
    ${after}=    Payout Snapshot    ${record}[payroll_id]
    Should Be Equal    ${after}    ${before}    msg=Paying ${FIRST_NAME} a second time changed the payout records.
    Select Payroll    ${PAYROLL}
    ${row}=    Aide Row Named    ${FIRST_NAME}
    Element Should Not Contain    xpath:${row}/td[7]    QA-D15-AGAIN-${RUN_ID}

TC-D15-05 Processing The Payroll Pays Only The Remaining Manongs
    [Tags]    positive    destructive
    Skip If    not ${FIRST_PAID}    TC-D15-03 did not finish, so the remaining amount cannot be checked.
    Select Payroll    ${PAYROLL}
    ${disbursed_before}=    Metric Amount    Total Disbursed
    ${net_reviewed}=    Metric Amount    Net payout
    ${remaining}=    Pending Payouts Total
    Click Button    xpath:${PROCESS_BUTTON}
    Wait Until Element Is Visible    xpath:${PROCESS_DIALOG}    timeout=5s
    ${quoted}=    Dialog Amount
    Should Be Equal As Numbers    ${quoted}    ${remaining}    precision=2
    ...    msg=The dialog quotes ${quoted} but the still-pending payouts add up to ${remaining}.
    Confirm Processing With Reference    ${PAYROLL_REF}
    Wait Until Payroll Status Is    ${PAYROLL}    Processed
    Set Suite Variable    ${ALL_PAID}    ${TRUE}
    Element Should Be Visible    xpath:${LOCKED_LABEL}
    Page Should Not Contain Element    xpath:${MARK_BUTTONS}
    Page Should Not Contain Element    xpath:${PROCESS_BUTTON}
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    ${hint}=    Metric Hint    Manongs paid
    Should Be Equal    ${hint}    ${rows} of ${rows} processed
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        IF    $name == $FIRST_NAME
            Manong Payout Should Be Locked    ${name}    ${FIRST_REF}
            Element Should Not Contain    xpath:${row}/td[7]    ${PAYROLL_REF}
            ...    message=Processing the payroll overwrote ${name}'s earlier reference number.
        ELSE
            Manong Payout Should Be Locked    ${name}    ${PAYROLL_REF}
        END
    END
    ${net_paid}=    Metric Amount    Net payout
    Should Be Equal As Numbers    ${net_paid}    ${net_reviewed}    precision=2
    ...    msg=The reviewed Net payout was ${net_reviewed} but the processed payroll shows ${net_paid}.
    ${disbursed_after}=    Metric Amount    Total Disbursed
    ${expected}=    Evaluate    $disbursed_before + $net_paid
    Should Be Equal As Numbers    ${disbursed_after}    ${expected}    precision=2
    ...    msg=Total Disbursed went from ${disbursed_before} to ${disbursed_after}, expected ${expected}.

TC-D15-06 The Paid Period Cannot Be Run Again
    [Tags]    negative
    Skip If    not ${ALL_PAID}    TC-D15-05 did not finish.
    ${record}=    Get Payroll    ${PAYROLL}
    Open Create Payroll Form    ${record}[start_date]    ${record}[end_date]    auto_assign=${FALSE}
    Click Button    xpath:${CREATE_DIALOG}//button[normalize-space()='Create draft']
    Wait Until Element Contains    xpath:${CREATE_DIALOG}    Bound on date range overlaps with an existing active payroll.    timeout=15s
    Click Button    xpath:${CREATE_DIALOG}//button[normalize-space()='Cancel']

*** Keywords ***
Start Payment Run
    Skip If    not $PAYROLL    Set D15_PAYROLL_CODE to a fresh payroll (2+ Manongs, nothing processed) to run D15.
    ${stamp}=    Get Time    epoch
    Set Suite Variable    ${RUN_ID}    ${stamp}
    Set Suite Variable    ${FIRST_REF}    QA-D15-${stamp}
    Set Suite Variable    ${PAYROLL_REF}    QA-D15-PAYROLL-${stamp}
    Sign In To QA Server    ${VALID_USER}    ${VALID_PASS}
    Open Payroll Page
    Select Payroll    ${PAYROLL}
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    Should Not Be Equal    ${status}    Processed    msg=${PAYROLL} is already processed. Give D15_PAYROLL_CODE a fresh payroll.
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${rows} >= 2    msg=${PAYROLL} needs at least 2 Manongs with bookings (it has ${rows}).
    ${locked}=    Get Element Count    xpath:${AIDE_ROWS}\[td[8][normalize-space()='Locked']]
    Should Be Equal As Integers    ${locked}    0    msg=${PAYROLL} already has processed payouts. Give D15_PAYROLL_CODE a fresh payroll.

Make Sure Payroll Is In Draft
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    IF    $status == 'Reviewed'    Return Payroll To Draft    ${PAYROLL}
    Payroll Status Should Be    ${PAYROLL}    Draft

Make Sure Payroll Is Reviewed
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    IF    $status == 'Draft'    Mark Payroll As Reviewed    ${PAYROLL}
    Payroll Status Should Be    ${PAYROLL}    Reviewed

Manong Payout Should Be Locked
    [Arguments]    ${name}    ${reference}
    ${row}=    Aide Row Named    ${name}
    Element Text Should Be    xpath:${row}/td[7]/span[1]    Processed
    Element Should Contain    xpath:${row}/td[7]    ${reference}
    Element Text Should Be    xpath:${row}/td[8]    Locked

Other Manongs Should Still Be Pending
    [Arguments]    ${paid_name}
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        IF    $name == $paid_name    CONTINUE
        ${status}=    Payout Status Of    ${row}
        Should Be Equal    ${status}    Pending    msg=${name} changed to ${status} although only ${paid_name} was processed.
        Element Should Be Enabled    xpath:${row}/td[8]/button[normalize-space()='Mark processed']
    END

Pending Payouts Total
    [Documentation]    Sum of the Final Payout of every Manong row that is still Pending.
    ${total}=    Set Variable    ${0}
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        ${status}=    Payout Status Of    ${row}
        IF    $status != 'Pending'    CONTINUE
        ${payout}=    Amount At    xpath:${row}/td[6]
        ${total}=    Evaluate    $total + $payout
    END
    RETURN    ${total}
