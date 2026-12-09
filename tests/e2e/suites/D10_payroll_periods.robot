*** Settings ***
Documentation     D10 payroll period creation and date validation against a QA backend.
Resource          ../resources/common.robot
Test Setup        Open Payroll Periods
Test Teardown     Close All Browsers
Test Tags         D10

*** Variables ***
${START}           2026-01-05
${END}             2026-01-16
${EXISTING_START}  2026-01-19
${EXISTING_END}    2026-01-30
${OVERLAP_START}   2026-01-21
${OVERLAP_END}     2026-01-23
${TABLE}           //section[.//h2[normalize-space()='Payroll Runs']]//table
${ROWS}            xpath:${TABLE}/tbody/tr[td[5]]
${DIALOG}          xpath://div[@role='dialog' and @aria-label='Create payroll run...']
${START_INPUT}     ${DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='Start Date']]
${END_INPUT}       ${DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='End Date']]
${SUBMIT}          ${DIALOG}//button[normalize-space()='Create draft']
${CANCEL}          ${DIALOG}//button[normalize-space()='Cancel']

*** Test Cases ***
TC-D10-01 A Valid Payroll Period Is Created As Draft
    ${before}=    Get Element Count    ${ROWS}
    ${row}=    Payroll Row For Dates    ${START}    ${END}
    Page Should Not Contain Element    ${row}
    Open Create Payroll Form    ${START}    ${END}
    Click Button    ${SUBMIT}
    Wait Until Element Is Not Visible    ${DIALOG}    timeout=15s
    Wait Until Element Is Visible    ${row}    timeout=15s
    ${expected}=    Evaluate    $before + 1
    Page Should Contain Element    ${ROWS}    limit=${expected}
    Page Should Contain Element    ${row}    limit=1
    Element Text Should Be    ${row}/td[3]    Draft
    Element Text Should Be    ${row}/td[4]    0
    Element Text Should Be    ${row}/td[5]    ₱0.00
    Click Button    xpath://button[normalize-space()='Delete draft']
    Wait Until Element Is Not Visible    ${row}    timeout=15s
    Wait Until Keyword Succeeds    15s    500ms    Page Should Contain Element    ${ROWS}    limit=${before}

TC-D10-02 An End Date Before The Start Date Is Refused
    ${before}=    Get Element Count    ${ROWS}
    ${row}=    Payroll Row For Dates    ${END}    ${START}
    Open Create Payroll Form    ${END}    ${START}
    Click Button    ${SUBMIT}
    ${end}=    Get WebElement    ${END_INPUT}
    ${range_underflow}=    Execute Javascript    return arguments[0].validity.rangeUnderflow;    ARGUMENTS    ${end}
    Should Be True    ${range_underflow}    The end date must be earlier than the input's minimum valid date.
    Element Should Be Visible    ${DIALOG}
    Click Button    ${CANCEL}
    Reload Page
    Open Payroll Table
    Page Should Contain Element    ${ROWS}    limit=${before}
    Page Should Not Contain Element    ${row}

TC-D10-03 An Overlapping Payroll Period Is Refused
    ${before}=    Get Element Count    ${ROWS}
    Should Be True    $EXISTING_START < $OVERLAP_START < $OVERLAP_END < $EXISTING_END
    ${existing}=    Payroll Row For Dates    ${EXISTING_START}    ${EXISTING_END}
    Page Should Not Contain Element    ${existing}
    ${overlap}=    Payroll Row For Dates    ${OVERLAP_START}    ${OVERLAP_END}
    Page Should Not Contain Element    ${overlap}
    TRY
        Open Create Payroll Form    ${EXISTING_START}    ${EXISTING_END}
        Click Button    ${SUBMIT}
        Wait Until Element Is Not Visible    ${DIALOG}    timeout=15s
        Wait Until Element Is Visible    ${existing}    timeout=15s
        Open Create Payroll Form    ${OVERLAP_START}    ${OVERLAP_END}
        Click Button    ${SUBMIT}
        Wait Until Element Contains    ${DIALOG}    Bound on date range overlaps with an existing active payroll.    timeout=15s
        Click Button    ${CANCEL}
        Reload Page
        Open Payroll Table
        Page Should Not Contain Element    ${overlap}
        ${expected}=    Evaluate    $before + 1
        Page Should Contain Element    ${ROWS}    limit=${expected}
    FINALLY
        Reload Page
        Open Payroll Table
        Delete Test Draft If Present    ${overlap}
        Delete Test Draft If Present    ${existing}
    END
    Wait Until Keyword Succeeds    15s    500ms    Page Should Contain Element    ${ROWS}    limit=${before}

*** Keywords ***
Delete Test Draft If Present
    [Arguments]    ${row}
    ${count}=    Get Element Count    ${row}
    IF    $count == 0
        RETURN
    END
    Page Should Contain Element    ${row}    limit=1
    Element Text Should Be    ${row}/td[3]    Draft
    Element Text Should Be    ${row}/td[4]    0
    Click Element    ${row}
    ${delete}=    Set Variable    xpath://button[normalize-space()='Delete draft']
    Wait Until Keyword Succeeds    15s    500ms    Element Should Be Enabled    ${delete}
    Click Button    ${delete}
    Wait Until Element Is Not Visible    xpath:${TABLE}//td[normalize-space()='Loading payrolls...']    timeout=15s
    Wait Until Page Does Not Contain Element    ${row}    timeout=15s

Open Payroll Periods
    Open Login Page
    Log In As Valid Admin    ${QA_DISBURSEMENT_USER}    ${QA_PASSWORD}
    Open Payroll Table

Open Payroll Table
    ${nav}=    Set Variable    xpath://button[normalize-space()='Payroll periods']
    Wait Until Element Is Visible    ${nav}    timeout=15s
    Click Button    ${nav}
    Wait Until Element Is Visible    xpath:${TABLE}    timeout=15s
    Wait Until Element Is Not Visible    xpath:${TABLE}//td[normalize-space()='Loading payrolls...']    timeout=15s

Open Create Payroll Form
    [Arguments]    ${start}    ${end}
    Click Button    xpath://button[normalize-space()='+ New Payroll']
    Wait Until Element Is Visible    ${DIALOG}
    Set Date Field    ${START_INPUT}    ${start}
    Set Date Field    ${END_INPUT}    ${end}
    Unselect Checkbox    ${DIALOG}//input[@type='checkbox']

Set Date Field
    [Arguments]    ${locator}    ${date}
    ${input}=    Get WebElement    ${locator}
    Execute Javascript
    ...    const [input, date] = arguments;
    ...    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, date);
    ...    input.dispatchEvent(new Event('input', { bubbles: true }));
    ...    input.dispatchEvent(new Event('change', { bubbles: true }));
    ...    ARGUMENTS    ${input}    ${date}
    Element Attribute Value Should Be    ${locator}    value    ${date}

Payroll Row For Dates
    [Arguments]    ${start}    ${end}
    ${range}=    Execute Javascript
    ...    const formatter = new Intl.DateTimeFormat('en-PH', { month: 'short', day: 'numeric', year: 'numeric' });
    ...    return Array.from(arguments, date => formatter.format(new Date(date + 'T00:00:00'))).join(' - ');
    ...    ARGUMENTS    ${start}    ${end}
    ${row}=    Catenate    SEPARATOR=    ${ROWS}    [td[2][normalize-space()='${range}']]
    RETURN    ${row}
