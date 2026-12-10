*** Settings ***
Documentation     D14: the admin reviews the payroll totals before marking a payroll Reviewed.
...               Uses three payrolls that already exist on the QA backend:
...               PR-1011-20261208 is Reviewed with 3 Manongs and nothing paid, PR-1005-20261208 is
...               Processed, and an empty Draft covers Feb 2-6 2027. TC-D14-03 finds that Draft by its dates;
...               if it is missing, create it in the app with "Auto-assign eligible disbursements" unticked.
...               Only TC-D14-02 changes anything: it returns PR-1011 to Draft and marks it Reviewed
...               again before it ends.
Resource          ../resources/payroll.robot
Suite Setup       Open Payroll Page
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page
Test Tags         D14

*** Variables ***
${REVIEWED_PAYROLL}     PR-1011-20261208
${PROCESSED_PAYROLL}    PR-1005-20261208
${EMPTY_DRAFT_PERIOD}    Feb 2, 2027 - Feb 6, 2027

*** Test Cases ***
TC-D14-01 Payroll Totals Add Up
    [Documentation]    The cards add up, the Manong rows add up to the cards, and each Manong's bookings add up.
    [Tags]    positive    readonly
    FOR    ${code}    IN    ${REVIEWED_PAYROLL}    ${PROCESSED_PAYROLL}
        Select Payroll    ${code}
        Totals Should Add Up    ${code}
    END

TC-D14-02 Reviewing Requires Checking The Totals And Can Be Undone
    [Documentation]    Returns PR-1011 to Draft, checks the review rules, then marks it Reviewed again.
    [Tags]    positive    reversible
    Select Payroll    ${REVIEWED_PAYROLL}
    Payroll Status Should Be    ${REVIEWED_PAYROLL}    Reviewed
    ${before}=    Read Totals
    Return Payroll To Draft    ${REVIEWED_PAYROLL}
    Element Should Not Contain    xpath://h2[normalize-space()='${REVIEWED_PAYROLL}']/../following-sibling::p    Reviewed by
    ${draft}=    Read Totals
    Should Be Equal    ${draft}    ${before}    msg=The totals changed when the payroll went back to Draft.
    # A Draft cannot be reviewed until the totals are confirmed, and nothing in it can be paid out.
    Checkbox Should Not Be Selected    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}
    Element Attribute Value Should Be    xpath:${REVIEW_BUTTON}    title    Confirm that you checked the totals first
    Page Should Not Contain Element    xpath:${PROCESS_BUTTON}    message=A Draft payroll must not offer "Process payroll".
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Page Should Contain Element    xpath:${MARK_BUTTONS}\[@disabled]    limit=${rows}
    ...    message=Every Manong in a Draft payroll should have a disabled "Mark processed" button.
    Select Checkbox    xpath:${TOTALS_CHECKBOX}
    Element Should Be Enabled    xpath:${REVIEW_BUTTON}
    Click Below Header    xpath:${REVIEW_BUTTON}
    Wait Until Payroll Status Is    ${REVIEWED_PAYROLL}    Reviewed
    Element Should Contain    xpath://h2[normalize-space()='${REVIEWED_PAYROLL}']/../following-sibling::p    Reviewed by ${VALID_DISPLAY_NAME}
    ${after}=    Read Totals
    Should Be Equal    ${after}    ${before}    msg=The totals changed when the payroll was marked as reviewed.
    [Teardown]    Make Sure Payroll Is Reviewed    ${REVIEWED_PAYROLL}

TC-D14-03 An Empty Draft Cannot Be Reviewed
    [Tags]    negative    readonly
    ${empty_draft}=    Payroll Code For Period    ${EMPTY_DRAFT_PERIOD}
    Select Payroll    ${empty_draft}
    Payroll Status Should Be    ${empty_draft}    Draft
    Page Should Contain    No disbursements linked to this payroll.
    Element Should Be Disabled    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}
    Element Attribute Value Should Be    xpath:${REVIEW_BUTTON}    title    Add eligible disbursements before reviewing

TC-D14-04 A Processed Payroll Cannot Be Reviewed Or Reopened
    [Tags]    negative    readonly
    Select Payroll    ${PROCESSED_PAYROLL}
    Payroll Status Should Be    ${PROCESSED_PAYROLL}    Processed
    Element Should Be Visible    xpath:${LOCKED_LABEL}
    FOR    ${button}    IN    ${REVIEW_BUTTON}    ${REOPEN_BUTTON}    ${DELETE_BUTTON}
        Page Should Not Contain Element    xpath:${button}    message=A Processed payroll still shows ${button}.
    END

*** Keywords ***
Make Sure Payroll Is Reviewed
    [Documentation]    Cleanup for TC-D14-02: if the test stopped while the payroll was a Draft, review it again.
    [Arguments]    ${code}
    Reset Payroll Page
    Select Payroll    ${code}
    ${status}=    Payroll Status    ${code}
    IF    $status == 'Draft'    Mark Payroll As Reviewed    ${code}

Totals Should Add Up
    [Documentation]    Cards add up, the Manong rows add up to the cards, and each Manong's bookings add up.
    [Arguments]    ${code}
    ${totals}=    Read Totals
    ${expected_net}=    Evaluate    $totals['gross'] + $totals['commission'] + $totals['adjustment']
    Should Be Equal As Numbers    ${totals}[net]    ${expected_net}    precision=2
    ...    msg=${code}: Net payout ${totals}[net] does not equal Gross + Commission + Adjustments (${expected_net}).
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${rows} > 0    msg=Payroll ${code} has no Manong rows to check.
    &{sums}=    Create Dictionary    gross=${0}    commission=${0}    adjustment=${0}    net=${0}    bookings=${0}
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        &{line}=    Manong Row Should Add Up    ${row}
        FOR    ${key}    IN    gross    commission    adjustment    net    bookings
            ${total}=    Evaluate    $sums[$key] + $line[$key]
            Set To Dictionary    ${sums}    ${key}    ${total}
        END
    END
    Should Be Equal As Numbers    ${sums}[gross]    ${totals}[gross]    precision=2    msg=${code}: the Manong rows' Gross does not add up to the Gross services card.
    Should Be Equal As Numbers    ${sums}[commission]    ${totals}[commission]    precision=2    msg=${code}: the Manong rows' Commission does not add up to the Commission card.
    Should Be Equal As Numbers    ${sums}[adjustment]    ${totals}[adjustment]    precision=2    msg=${code}: the Manong rows' Adjustment does not add up to the Adjustments card.
    Should Be Equal As Numbers    ${sums}[net]    ${totals}[net]    precision=2    msg=${code}: the Manong rows' Final Payout does not add up to the Net payout card.
    ${hint}=    Metric Hint    Gross services
    Should Match Regexp    ${hint}    ^${sums}[bookings] bookings?$    msg=${code}: the Gross services card counts "${hint}" but the rows list ${sums}[bookings].

Manong Row Should Add Up
    [Documentation]    Checks one Manong row against its own bookings and returns the row's amounts.
    [Arguments]    ${row}
    ${name}=    Aide Name    ${row}
    ${bookings}=    Booking Count In Row    ${row}
    ${gross}=    Amount At    xpath:${row}/td[3]
    ${commission}=    Amount At    xpath:${row}/td[4]
    ${adjustment}=    Amount At    xpath:${row}/td[5]
    ${net}=    Amount At    xpath:${row}/td[6]
    ${expected}=    Evaluate    $gross + $commission + $adjustment
    Should Be Equal As Numbers    ${net}    ${expected}    precision=2
    ...    msg=${name}: Final Payout ${net} does not equal Gross + Commission + Adjustment (${expected}).
    Expand Aide Row    ${row}
    ${lines}=    Booking Rows Of    ${row}
    ${count}=    Get Element Count    xpath:${lines}
    Should Be Equal As Integers    ${count}    ${bookings}    msg=${name}: the row says ${bookings} bookings but ${count} are listed.
    ${booking_total}=    Set Variable    ${0}
    FOR    ${j}    IN RANGE    1    ${count} + 1
        ${line}=    Set Variable    (${lines})[${j}]
        ${code}=    Get Text    xpath:${line}/td[2]/span[1]
        ${b_gross}=    Amount At    xpath:${line}/td[3]
        ${b_commission}=    Amount At    xpath:${line}/td[4]
        ${b_adjustment}=    Amount At    xpath:${line}/td[5]
        ${b_total}=    Amount At    xpath:${line}/td[6]
        ${b_expected}=    Evaluate    $b_gross + $b_commission + $b_adjustment
        Should Be Equal As Numbers    ${b_total}    ${b_expected}    precision=2
        ...    msg=${name}, booking ${code}: Grand Total ${b_total} does not equal Gross + Commission + Adjustment (${b_expected}).
        ${booking_total}=    Evaluate    $booking_total + $b_total
    END
    Should Be Equal As Numbers    ${booking_total}    ${net}    precision=2
    ...    msg=${name}: the bookings add up to ${booking_total} but the row's Final Payout is ${net}.
    Collapse Aide Row    ${row}
    &{line_totals}=    Create Dictionary    gross=${gross}    commission=${commission}    adjustment=${adjustment}    net=${net}    bookings=${bookings}
    RETURN    ${line_totals}
