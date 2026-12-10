*** Settings ***
Documentation     D15: once a Manong's payout is marked processed, it is locked and can never be paid again.
...               Uses two payrolls that already exist on the QA backend and only reads:
...               PR-1005-20261208 is Processed (every payout locked) and PR-1011-20261208 is Reviewed
...               with nothing paid (the payout dialog is opened, then cancelled).
...               That a Draft cannot be paid out is checked in TC-D14-02, while PR-1011 is a Draft.
...               Confirming a real payout cannot be undone, so it is the manual test MT-D15-01 in
...               tests/test-cases/D13-D15_payroll.md.
Resource          ../resources/payroll.robot
Suite Setup       Open Payroll Page
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page
Test Tags         D15    readonly

*** Variables ***
${PROCESSED_PAYROLL}    PR-1005-20261208
${REVIEWED_PAYROLL}     PR-1011-20261208

*** Test Cases ***
TC-D15-01 Processed Payouts Are Locked And Cannot Be Paid Again
    [Tags]    negative
    Select Payroll    ${PROCESSED_PAYROLL}
    Payroll Status Should Be    ${PROCESSED_PAYROLL}    Processed
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${rows} > 0    msg=${PROCESSED_PAYROLL} has no Manong rows to check.
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        ${status}=    Payout Status Of    ${row}
        Should Be Equal    ${status}    Processed    msg=${name}'s payout shows ${status} in a processed payroll.
        Element Text Should Be    xpath:${row}/td[8]    Locked
    END
    Page Should Not Contain Element    xpath:${MARK_BUTTONS}    message=A processed payroll still offers "Mark processed".
    Page Should Not Contain Element    xpath:${PROCESS_BUTTON}    message=A processed payroll still offers "Process payroll".
    ${hint}=    Metric Hint    Manongs paid
    Should Be Equal    ${hint}    ${rows} of ${rows} processed

TC-D15-02 A Reviewed Payroll Can Pay Each Manong
    [Documentation]    Before anything is paid, every payout is Pending and has a usable "Mark processed" button.
    [Tags]    positive
    Select Payroll    ${REVIEWED_PAYROLL}
    Payroll Status Should Be    ${REVIEWED_PAYROLL}    Reviewed
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${rows} > 0    msg=${REVIEWED_PAYROLL} has no Manong rows to check.
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        ${status}=    Payout Status Of    ${row}
        Should Be Equal    ${status}    Pending    msg=${name}'s payout is ${status} although nothing was paid.
        Element Should Be Enabled    xpath:${row}/td[8]/button[normalize-space()='Mark processed']
    END
    Element Should Be Enabled    xpath:${PROCESS_BUTTON}
    ${hint}=    Metric Hint    Manongs in payroll
    Should Be Equal    ${hint}    0 of ${rows} processed

TC-D15-03 Cancelling The Confirmation Pays Nothing
    [Documentation]    The dialog quotes the Manong's Final Payout. Cancelling it leaves the payout Pending.
    [Tags]    negative
    Select Payroll    ${REVIEWED_PAYROLL}
    Payroll Status Should Be    ${REVIEWED_PAYROLL}    Reviewed
    ${row}=    Aide Row    1
    ${name}=    Aide Name    ${row}
    ${payout}=    Amount At    xpath:${row}/td[6]
    Open Process Dialog For Row    ${row}
    ${quoted}=    Dialog Amount
    Should Be Equal As Numbers    ${quoted}    ${payout}    precision=2
    ...    msg=The dialog quotes ${quoted} but ${name}'s Final Payout is ${payout}.
    Input Text    xpath:${PROCESS_DIALOG}//input[@type='text']    QA-D15-CANCELLED
    Click Button    xpath:${PROCESS_DIALOG}//button[normalize-space()='Cancel']
    Wait Until Page Does Not Contain Element    xpath:${PROCESS_DIALOG}    timeout=5s
    Reset Payroll Page
    Select Payroll    ${REVIEWED_PAYROLL}
    ${row}=    Aide Row Named    ${name}
    ${status}=    Payout Status Of    ${row}
    Should Be Equal    ${status}    Pending    msg=Cancelling changed ${name}'s payout to ${status}.
    Element Should Not Contain    xpath:${row}/td[7]    QA-D15-CANCELLED
    Element Should Be Enabled    xpath:${row}/td[8]/button[normalize-space()='Mark processed']
