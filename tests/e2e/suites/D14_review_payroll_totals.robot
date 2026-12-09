*** Settings ***
Documentation     D14: the admin reviews payroll totals before the payroll can be processed.
...               Defaults point at the QA backend: PR-1011-20261208 (Reviewed, nothing paid yet) is the
...               review fixture, PR-1005-20261208 is Processed and PR-1004-20261208 is an empty Draft.
...               The suite moves the review fixture back to Draft for the run and marks it Reviewed again
...               at the end, so it can be repeated. TC-D14-06 runs inside the D15 suite, because it needs
...               a payout that has already been processed.
Resource          ../resources/payroll.robot
Suite Setup       Start Review Run
Suite Teardown    Finish Review Run
Test Setup        Reset Payroll Page
Test Tags         D14

*** Variables ***
${PAYROLL}              %{D14_PAYROLL_CODE=PR-1011-20261208}
${PROCESSED_PAYROLL}    %{D14_PROCESSED_PAYROLL_CODE=PR-1005-20261208}
${EMPTY_PAYROLL}        %{D14_EMPTY_PAYROLL_CODE=PR-1004-20261208}
${EMPTY_START}          %{D14_EMPTY_START_DATE=2031-01-01}
${EMPTY_END}            %{D14_EMPTY_END_DATE=2031-01-15}
${ORIGINAL_STATUS}      ${EMPTY}

*** Test Cases ***
TC-D14-01 Payroll Totals Add Up
    [Documentation]    Runs on the review fixture and on the processed payroll.
    [Tags]    positive    readonly
    @{codes}=    Evaluate    [code for code in ($PAYROLL, $PROCESSED_PAYROLL) if code]
    Skip If    not $codes    Set D14_PAYROLL_CODE and/or D14_PROCESSED_PAYROLL_CODE.
    FOR    ${code}    IN    @{codes}
        Select Payroll    ${code}
        Totals Should Add Up    ${code}
    END

TC-D14-02 Reviewing Requires Confirming The Totals
    [Tags]    negative    readonly
    Skip If    not $PAYROLL    Set D14_PAYROLL_CODE to a Draft or Reviewed payroll that has bookings.
    Select Payroll    ${PAYROLL}
    Payroll Status Should Be    ${PAYROLL}    Draft
    Checkbox Should Not Be Selected    xpath:${TOTALS_CHECKBOX}
    Element Should Be Enabled    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}
    Element Attribute Value Should Be    xpath:${REVIEW_BUTTON}    title    Confirm that you checked the totals first
    Select Checkbox    xpath:${TOTALS_CHECKBOX}
    Element Should Be Enabled    xpath:${REVIEW_BUTTON}
    Unselect Checkbox    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}
    Page Should Not Contain Element    xpath:${PROCESS_BUTTON}    message=A Draft payroll must not offer "Process payroll".
    Page Should Not Contain Element    xpath:${MARK_BUTTONS}\[not(@disabled)]    message=A Draft payroll must not let a payout be processed.

TC-D14-03 An Empty Draft Cannot Be Reviewed
    [Documentation]    Uses the existing empty draft, or creates one over unused dates when D14_EMPTY_PAYROLL_CODE is blank.
    [Tags]    negative    reversible
    IF    $EMPTY_PAYROLL
        Select Payroll    ${EMPTY_PAYROLL}
        Payroll Status Should Be    ${EMPTY_PAYROLL}    Draft
    ELSE
        Create Empty Draft
    END
    Page Should Contain    No disbursements linked to this payroll.
    Element Should Be Disabled    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}
    Element Attribute Value Should Be    xpath:${REVIEW_BUTTON}    title    Add eligible disbursements before reviewing
    [Teardown]    Remove Created Empty Draft

TC-D14-04 Reviewing Keeps The Totals And Can Be Undone
    [Tags]    positive    reversible
    Skip If    not $PAYROLL    Set D14_PAYROLL_CODE to a Draft or Reviewed payroll that has bookings.
    Select Payroll    ${PAYROLL}
    ${before}=    Read Totals
    Mark Payroll As Reviewed    ${PAYROLL}
    Element Should Contain    xpath://h2[normalize-space()='${PAYROLL}']/../following-sibling::p    Reviewed by ${VALID_DISPLAY_NAME}
    ${reviewed}=    Read Totals
    Should Be Equal    ${reviewed}    ${before}    msg=The totals changed when the payroll was marked as reviewed.
    Element Should Be Enabled    xpath:${PROCESS_BUTTON}
    Element Should Be Enabled    xpath:(${MARK_BUTTONS})[1]
    Return Payroll To Draft    ${PAYROLL}
    Element Should Not Contain    xpath://h2[normalize-space()='${PAYROLL}']/../following-sibling::p    Reviewed by
    ${reopened}=    Read Totals
    Should Be Equal    ${reopened}    ${before}    msg=The totals changed when the payroll went back to Draft.
    [Teardown]    Put Payroll Back To Draft    ${PAYROLL}

TC-D14-05 The Totals Confirmation Does Not Carry Over
    [Tags]    negative    readonly
    Skip If    not $PAYROLL    Set D14_PAYROLL_CODE to a Draft or Reviewed payroll that has bookings.
    Select Payroll    ${PAYROLL}
    Select Checkbox    xpath:${TOTALS_CHECKBOX}
    Element Should Be Enabled    xpath:${REVIEW_BUTTON}
    Select Another Payroll Than    ${PAYROLL}
    Select Payroll    ${PAYROLL}
    Checkbox Should Not Be Selected    xpath:${TOTALS_CHECKBOX}
    Element Should Be Disabled    xpath:${REVIEW_BUTTON}

TC-D14-07 A Processed Payroll Offers No Review Or Payment Actions
    [Tags]    negative    readonly
    Skip If    not $PROCESSED_PAYROLL    Set D14_PROCESSED_PAYROLL_CODE to any Processed payroll.
    Select Payroll    ${PROCESSED_PAYROLL}
    Payroll Status Should Be    ${PROCESSED_PAYROLL}    Processed
    Element Should Be Visible    xpath:${LOCKED_LABEL}
    FOR    ${button}    IN    ${REVIEW_BUTTON}    ${REOPEN_BUTTON}    ${PROCESS_BUTTON}    ${DELETE_BUTTON}    ${MARK_BUTTONS}
        Page Should Not Contain Element    xpath:${button}    message=A Processed payroll still shows ${button}.
    END
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    FOR    ${i}    IN RANGE    1    ${rows} + 1
        ${row}=    Aide Row    ${i}
        Element Text Should Be    xpath:${row}/td[8]    Locked
        Element Text Should Be    xpath:${row}/td[7]/span[1]    Processed
    END

*** Keywords ***
Start Review Run
    [Documentation]    Logs in and makes sure the review fixture starts in Draft.
    Open Payroll Page
    IF    not $PAYROLL    RETURN
    Select Payroll    ${PAYROLL}
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    Set Suite Variable    ${ORIGINAL_STATUS}    ${status}
    Should Not Be Equal    ${status}    Processed    msg=D14_PAYROLL_CODE must be a Draft or Reviewed payroll; ${PAYROLL} is Processed.
    ${rows}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${rows} > 0    msg=${PAYROLL} has no bookings to review.
    IF    $status == 'Reviewed'
        ${locked}=    Get Element Count    xpath:${AIDE_ROWS}\[td[8][normalize-space()='Locked']]
        Should Be Equal As Integers    ${locked}    0    msg=${PAYROLL} already has processed payouts, so it cannot go back to Draft.
        Return Payroll To Draft    ${PAYROLL}
    END

Finish Review Run
    [Documentation]    Puts the review fixture back to Reviewed if it started that way.
    ${result}    ${message}=    Run Keyword And Ignore Error    Restore Original Status
    IF    $result == 'FAIL'    Log    Could not put ${PAYROLL} back to ${ORIGINAL_STATUS}: ${message}    WARN
    Close All Browsers

Restore Original Status
    IF    $ORIGINAL_STATUS != 'Reviewed'    RETURN
    Reset Payroll Page
    Select Payroll    ${PAYROLL}
    ${status}=    Get Text    xpath://h2[normalize-space()='${PAYROLL}']/following-sibling::span[1]
    IF    $status == 'Draft'    Mark Payroll As Reviewed    ${PAYROLL}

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

Create Empty Draft
    ${row}=    Payroll Row For Dates    ${EMPTY_START}    ${EMPTY_END}
    Page Should Not Contain Element    ${row}
    ...    message=A payroll already covers ${EMPTY_START} to ${EMPTY_END}; set D14_EMPTY_START_DATE and D14_EMPTY_END_DATE to unused dates.
    Open Create Payroll Form    ${EMPTY_START}    ${EMPTY_END}    auto_assign=${FALSE}
    Click Button    xpath:${CREATE_DIALOG}//button[normalize-space()='Create draft']
    Wait Until Element Is Not Visible    xpath:${CREATE_DIALOG}    timeout=15s
    Wait Until Element Is Visible    ${row}    timeout=15s
    ${code}=    Get Text    ${row}/td[1]
    Select Payroll    ${code}

Remove Created Empty Draft
    IF    not $EMPTY_PAYROLL    Delete Empty Draft For Dates    ${EMPTY_START}    ${EMPTY_END}

Put Payroll Back To Draft
    [Documentation]    Cleanup: returns the fixture to Draft if a failed case left it Reviewed.
    [Arguments]    ${code}
    Reset Payroll Page
    Select Payroll    ${code}
    ${reopen}=    Get Element Count    xpath:${REOPEN_BUTTON}
    IF    ${reopen} > 0    Return Payroll To Draft    ${code}
