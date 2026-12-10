*** Settings ***
Resource          ../resources/common.robot
Resource          ../resources/payroll.robot
Library           Collections
Library           String

Suite Setup       Open Payroll Page As Disbursement Admin
Suite Teardown    Close All Browsers
Test Setup        Reset Payroll Page

*** Variables ***
${TARGET_PAYROLL_CODE}    ${EMPTY}
${CURRENCY_SYMBOL}        ₱

*** Test Cases ***
TC-D12-01 Disbursement Admin Sees All Breakdown Columns For Each Aide
    [Documentation]    Verify D12 core UI: disbursement admin sees aide name, booking count,
    ...                gross service amount, deductions, adjustments, and final payout.
    [Tags]    D12    payroll    smoke
    ${code}=    Select Populated Payroll Run    ${TARGET_PAYROLL_CODE}
    Element Should Be Visible    xpath:${BREAKDOWN}
    Page Should Contain Element    xpath:${BREAKDOWN}//th[normalize-space()='Final Payout']

    ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${aide_count} > 0    msg=Expected at least one aide row in payroll ${code}.

    FOR    ${i}    IN RANGE    1    ${aide_count} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        Should Not Be Empty    ${name}    msg=Aide name is blank on row ${i}.

        ${bookings_btn_text}=    Get Text    xpath:${row}/td[2]/button
        Should Match Regexp    ${bookings_btn_text}    ^\\d+\\s+booking
        ...    msg=Unexpected booking count label for ${name}: ${bookings_btn_text}

        ${gross_text}=         Get Text    xpath:${row}/td[3]
        ${deduction_text}=     Get Text    xpath:${row}/td[4]
        ${adjustment_text}=    Get Text    xpath:${row}/td[5]
        ${payout_text}=        Get Text    xpath:${row}/td[6]

        Should Contain    ${gross_text}         ${CURRENCY_SYMBOL}
        Should Contain    ${deduction_text}     ${CURRENCY_SYMBOL}
        Should Contain    ${adjustment_text}    ${CURRENCY_SYMBOL}
        Should Contain    ${payout_text}        ${CURRENCY_SYMBOL}

        ${gross}=        Money Value    ${gross_text}
        ${deduction}=    Money Value    ${deduction_text}
        IF    ${gross} > 0
            Should Be True    ${deduction} <= 0
            ...    msg=Expected non-positive deduction for ${name} when gross is ${gross}, got: ${deduction_text}
        END
    END

TC-D12-02 Each Aide Final Payout Equals Gross Minus Deductions Plus Adjustments
    [Documentation]    Verify per-aide arithmetic transparency:
    ...                Final Payout == round(Gross - abs(Deductions) + Adjustments, 2).
    [Tags]    D12    payroll    calculation
    ${code}=    Select Populated Payroll Run    ${TARGET_PAYROLL_CODE}
    ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${aide_count} > 0    msg=No aide rows found in payroll ${code}.

    FOR    ${i}    IN RANGE    1    ${aide_count} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        &{amounts}=    Read Aide Row Amounts    ${row}

        ${expected_payout}=    Evaluate
        ...    round(${amounts}[gross] - abs(${amounts}[deduction]) + ${amounts}[adjustment], 2)
        Should Be Equal As Numbers    ${amounts}[payout]    ${expected_payout}    precision=2
        ...    msg=Payout mismatch for ${name} in ${code}: displayed ${amounts}[payout], expected ${expected_payout} (gross=${amounts}[gross], deduction=${amounts}[deduction], adjustment=${amounts}[adjustment]).
    END

TC-D12-03 Aide Breakdown Columns Reconcile With Payroll Summary Cards
    [Documentation]    Verify that summing gross, deductions, adjustments, and final payout
    ...                across all aides matches the four top-level payroll summary cards.
    [Tags]    D12    payroll    reconciliation
    ${code}=    Select Populated Payroll Run    ${TARGET_PAYROLL_CODE}
    &{totals}=    Read Totals
    ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${aide_count} > 0    msg=No aide rows found in payroll ${code}.

    ${sum_gross}=         Set Variable    ${0.0}
    ${sum_deduction}=     Set Variable    ${0.0}
    ${sum_adjustment}=    Set Variable    ${0.0}
    ${sum_payout}=        Set Variable    ${0.0}

    FOR    ${i}    IN RANGE    1    ${aide_count} + 1
        ${row}=    Aide Row    ${i}
        &{amounts}=    Read Aide Row Amounts    ${row}
        ${sum_gross}=         Evaluate    round(${sum_gross} + ${amounts}[gross], 2)
        ${sum_deduction}=     Evaluate    round(${sum_deduction} + abs(${amounts}[deduction]), 2)
        ${sum_adjustment}=    Evaluate    round(${sum_adjustment} + ${amounts}[adjustment], 2)
        ${sum_payout}=        Evaluate    round(${sum_payout} + ${amounts}[payout], 2)
    END

    ${card_commission}=    Evaluate    round(abs(${totals}[commission]), 2)
    Should Be Equal As Numbers    ${sum_gross}         ${totals}[gross]         precision=2
    ...    msg=Gross mismatch: sum of aides (${sum_gross}) != Gross services card (${totals}[gross]).
    Should Be Equal As Numbers    ${sum_deduction}     ${card_commission}       precision=2
    ...    msg=Deduction mismatch: sum of aides (${sum_deduction}) != Commission card (${card_commission}).
    Should Be Equal As Numbers    ${sum_adjustment}    ${totals}[adjustment]    precision=2
    ...    msg=Adjustment mismatch: sum of aides (${sum_adjustment}) != Adjustments card (${totals}[adjustment]).
    Should Be Equal As Numbers    ${sum_payout}        ${totals}[net]           precision=2
    ...    msg=Net payout mismatch: sum of aides (${sum_payout}) != Net payout card (${totals}[net]).

TC-D12-04 Expanding An Aide Row Reveals Itemized Booking Breakdowns
    [Documentation]    Verify that each aide row expands to show the exact number of underlying
    ...                bookings with booking codes and peso figures, then collapses cleanly.
    [Tags]    D12    payroll    drilldown
    ${code}=    Select Populated Payroll Run    ${TARGET_PAYROLL_CODE}
    ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be True    ${aide_count} > 0    msg=No aide rows found in payroll ${code}.

    FOR    ${i}    IN RANGE    1    ${aide_count} + 1
        ${row}=    Aide Row    ${i}
        ${name}=    Aide Name    ${row}
        ${expected_bookings}=    Booking Count In Row    ${row}

        Expand Aide Row    ${row}
        ${booking_rows}=    Booking Rows Of    ${row}
        ${actual_bookings}=    Get Element Count    xpath:${booking_rows}
        Should Be Equal As Integers    ${actual_bookings}    ${expected_bookings}
        ...    msg=Expanded booking row count (${actual_bookings}) != badge count (${expected_bookings}) for ${name}.

        FOR    ${j}    IN RANGE    1    ${actual_bookings} + 1
            ${b_row}=    Set Variable    xpath:(${booking_rows})[${j}]
            ${b_code}=    Get Text    ${b_row}/td[2]/span[1]
            ${b_text}=    Get Text    ${b_row}
            Should Not Be Empty    ${b_code}    msg=Missing booking code on sub-row ${j} for ${name}.
            Should Contain    ${b_text}    ${CURRENCY_SYMBOL}
            ...    msg=Expected peso amounts in booking sub-row ${b_code} for ${name}.
        END

        Collapse Aide Row    ${row}
        Wait Until Element Is Not Visible    xpath:${row}/following-sibling::tr[1]/td/table    timeout=5s
    END

TC-D12-05 Breakdown Remains Transparent Across Payroll Statuses Without Mutating State
    [Documentation]    Verify D12 breakdown is visible across available statuses (Draft, Reviewed,
    ...                Processed) and inspecting it leaves the payroll status unchanged.
    [Tags]    D12    payroll    readonly
    ${run_count}=    Get Element Count    xpath:${RUN_ROWS}
    Should Be True    ${run_count} > 0    msg=No payroll runs available in Payroll Runs table.

    @{tested_statuses}=    Create List
    FOR    ${i}    IN RANGE    1    ${run_count} + 1
        ${code}=    Get Text    xpath:(${RUN_ROWS})[${i}]/td[1]
        Select Payroll    ${code}
        ${status_before}=    Payroll Status    ${code}
        ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
        IF    ${aide_count} > 0
            ${row}=    Aide Row    1
            &{amounts}=    Read Aide Row Amounts    ${row}
            ${expected}=    Evaluate
            ...    round(${amounts}[gross] - abs(${amounts}[deduction]) + ${amounts}[adjustment], 2)
            Should Be Equal As Numbers    ${amounts}[payout]    ${expected}    precision=2
            Append To List    ${tested_statuses}    ${status_before}
        END
        ${status_after}=    Payroll Status    ${code}
        Should Be Equal    ${status_before}    ${status_after}
        ...    msg=Viewing D12 breakdown mutated status of ${code} from ${status_before} to ${status_after}.
    END
    Should Not Be Empty    ${tested_statuses}
    ...    msg=None of the payroll runs contained aide rows to validate.

*** Keywords ***
Open Payroll Page As Disbursement Admin
    [Documentation]    Logs in using the QA disbursement administrator credentials from common.robot
    ...                and navigates to the Payroll periods view.
    Open Login Page
    Log In With    ${QA_DISBURSEMENT_USER}    ${QA_PASSWORD}
    Wait Until Element Is Visible    xpath://button[normalize-space()='Payroll periods']    timeout=15s
    Go To Payroll Runs

Select Populated Payroll Run
    [Documentation]    Selects ${preferred_code} if supplied; otherwise finds the first payroll run
    ...                that contains at least one aide disbursement row.
    [Arguments]    ${preferred_code}=${EMPTY}
    IF    '${preferred_code}' != '${EMPTY}'
        Select Payroll    ${preferred_code}
        RETURN    ${preferred_code}
    END

    ${run_count}=    Get Element Count    xpath:${RUN_ROWS}
    Should Be True    ${run_count} > 0    msg=No payroll runs found in the Payroll Runs table.

    FOR    ${i}    IN RANGE    1    ${run_count} + 1
        ${code}=    Get Text    xpath:(${RUN_ROWS})[${i}]/td[1]
        Select Payroll    ${code}
        ${aide_count}=    Get Element Count    xpath:${AIDE_ROWS}
        IF    ${aide_count} > 0    RETURN    ${code}
    END
    Fail    No payroll run in the Payroll Runs table contains aide rows. Seed at least one run with completed bookings.

Read Aide Row Amounts
    [Documentation]    Parses Gross (td[3]), Deductions (td[4]), Adjustments (td[5]), and Final Payout (td[6])
    ...                from an 8-column aide row using Money Value.
    [Arguments]    ${row}
    ${gross}=         Amount At    xpath:${row}/td[3]
    ${deduction}=     Amount At    xpath:${row}/td[4]
    ${adjustment}=    Amount At    xpath:${row}/td[5]
    ${payout}=        Amount At    xpath:${row}/td[6]
    &{amounts}=    Create Dictionary
    ...    gross=${gross}
    ...    deduction=${deduction}
    ...    adjustment=${adjustment}
    ...    payout=${payout}
    RETURN    ${amounts}