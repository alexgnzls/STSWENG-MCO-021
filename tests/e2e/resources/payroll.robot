*** Settings ***
Documentation     Shared keywords for the D13-D15 payroll suites (Payroll periods page).
...               Row keywords return plain XPath (no "xpath:" prefix) so they can be nested;
...               add "xpath:" where a row is used as a locator.
Resource          common.robot
Library           Collections
Library           String

*** Variables ***
${RUNS_TABLE}         //section[.//h2[normalize-space()='Payroll Runs']]//table
${RUN_ROWS}           ${RUNS_TABLE}/tbody/tr[td[5]]
${BREAKDOWN}          //table[.//th[normalize-space()='Final Payout']]
${AIDE_ROWS}          ${BREAKDOWN}/tbody/tr[count(td)=8]
${LOADING_ROW}        //td[normalize-space()='Loading disbursements...']
${EXCLUSIONS}         //section[.//h3[normalize-space()='Excluded from this run']]
${EXCLUDED_ITEMS}     ${EXCLUSIONS}//li
${EXCLUDED_BADGE}     ${EXCLUSIONS}//span[contains(normalize-space(), ' excluded')]
${TOTALS_CHECKBOX}    //label[contains(normalize-space(), 'I checked the totals')]//input[@type='checkbox']
${REVIEW_BUTTON}      //button[normalize-space()='Mark as reviewed']
${REOPEN_BUTTON}      //button[normalize-space()='Return to draft']
${PROCESS_BUTTON}     //button[normalize-space()='Process payroll']
${DELETE_BUTTON}      //button[normalize-space()='Delete draft']
${MARK_BUTTONS}       ${AIDE_ROWS}/td[8]/button[normalize-space()='Mark processed']
${PROCESS_DIALOG}     //form[.//label[contains(normalize-space(), 'Payout Reference Number')]]
${ACTION_ERROR}       //p[@role='alert']
${LOCKED_LABEL}       //span[normalize-space()='Finalized & locked']
${CREATE_DIALOG}      //div[@role='dialog' and @aria-label='Create payroll run...']

*** Keywords ***
Open Payroll Page
    Open Login Page
    Log In As Valid Admin
    Go To Payroll Runs

Go To Payroll Runs
    ${nav}=    Set Variable    xpath://button[normalize-space()='Payroll periods']
    Wait Until Element Is Visible    ${nav}    timeout=15s
    Click Button    ${nav}
    Wait Until Element Is Visible    xpath:${RUNS_TABLE}    timeout=15s
    Wait Until Element Is Not Visible    xpath:${RUNS_TABLE}//td[normalize-space()='Loading payrolls...']    timeout=15s

Reset Payroll Page
    Reload Page
    Go To Payroll Runs

Select Payroll
    [Arguments]    ${code}
    Should Not Be Empty    ${code}    msg=No payroll code was given for this case.
    ${row}=    Set Variable    xpath:${RUN_ROWS}\[td[1][normalize-space()='${code}']]
    Wait Until Page Contains Element    ${row}    timeout=15s    error=Payroll ${code} is not in the Payroll Runs table.
    ${shown}=    Get Element Count    xpath://h2[normalize-space()='${code}']
    IF    ${shown} == 0
        Click Element    ${row}
        Wait Until Element Is Visible    xpath://h2[normalize-space()='${code}']    timeout=15s
        Wait For Details Refresh
    ELSE
        Wait For Payroll Details
    END

Select Another Payroll Than
    [Arguments]    ${code}
    ${other}=    Set Variable    xpath:(${RUN_ROWS}\[not(td[1][normalize-space()='${code}'])])[1]
    ${count}=    Get Element Count    ${other}
    Skip If    ${count} == 0    Only one payroll exists, so there is nothing to switch to.
    ${other_code}=    Get Text    ${other}/td[1]
    Select Payroll    ${other_code}

Wait For Payroll Details
    Wait Until Page Does Not Contain    Loading disbursements...    timeout=15s
    Wait Until Page Does Not Contain    Checking excluded bookings for this period...    timeout=15s

Wait For Details Refresh
    [Documentation]    Gives the page a moment to start reloading the selected payroll, then waits for it to finish.
    FOR    ${_}    IN RANGE    5
        ${loading}=    Get Element Count    xpath:${LOADING_ROW}
        IF    ${loading} > 0    BREAK
        Sleep    300ms
    END
    Wait For Payroll Details

Payroll Status Should Be
    [Arguments]    ${code}    ${status}
    Element Text Should Be    xpath://h2[normalize-space()='${code}']/following-sibling::span[1]    ${status}

Wait Until Payroll Status Is
    [Arguments]    ${code}    ${status}
    Wait Until Keyword Succeeds    15s    300ms    Payroll Status Should Be    ${code}    ${status}
    Wait For Details Refresh

Mark Payroll As Reviewed
    [Arguments]    ${code}
    Payroll Status Should Be    ${code}    Draft
    Select Checkbox    xpath:${TOTALS_CHECKBOX}
    Click Button    xpath:${REVIEW_BUTTON}
    Wait Until Payroll Status Is    ${code}    Reviewed

Return Payroll To Draft
    [Arguments]    ${code}
    Click Button    xpath:${REOPEN_BUTTON}
    Wait Until Payroll Status Is    ${code}    Draft

Money Value
    [Documentation]    Turns screen amounts such as ₱1,200.00, −₱50.00 or −₱1.52 (15%) into numbers.
    [Arguments]    ${text}
    ${amount}=    Evaluate    round(float(re.sub(r'[^0-9.-]', '', $text.split('(')[0].replace('\\u2212', '-'))), 2)    modules=re
    RETURN    ${amount}

Amount At
    [Arguments]    ${locator}
    ${text}=    Get Text    ${locator}
    ${amount}=    Money Value    ${text}
    RETURN    ${amount}

Metric Amount
    [Arguments]    ${label}
    ${amount}=    Amount At    xpath://div[p[1][normalize-space()='${label}']]/p[2]
    RETURN    ${amount}

Metric Hint
    [Arguments]    ${label}
    ${hint}=    Get Text    xpath://div[p[1][normalize-space()='${label}']]/p[3]
    RETURN    ${hint}

Read Totals
    [Documentation]    The four money cards of the selected payroll.
    ${gross}=    Metric Amount    Gross services
    ${commission}=    Metric Amount    Commission
    ${adjustment}=    Metric Amount    Adjustments
    ${net}=    Metric Amount    Net payout
    &{totals}=    Create Dictionary    gross=${gross}    commission=${commission}    adjustment=${adjustment}    net=${net}
    RETURN    ${totals}

Aide Row
    [Arguments]    ${index}
    RETURN    (${AIDE_ROWS})[${index}]

Aide Row Named
    [Arguments]    ${name}
    RETURN    ${AIDE_ROWS}\[td[1]/div[1][normalize-space()='${name}']]

Aide Name
    [Arguments]    ${row}
    ${name}=    Get Text    xpath:${row}/td[1]/div[1]
    RETURN    ${name}

Payout Status Of
    [Arguments]    ${row}
    ${status}=    Get Text    xpath:${row}/td[7]/span[1]
    RETURN    ${status}

Booking Count In Row
    [Arguments]    ${row}
    ${text}=    Get Text    xpath:${row}/td[2]/button
    ${count}=    Evaluate    int($text.split()[0])
    RETURN    ${count}

Booking Rows Of
    [Arguments]    ${row}
    RETURN    ${row}/following-sibling::tr[1]/td/table/tbody/tr

Expand Aide Row
    [Arguments]    ${row}
    ${expanded}=    Get Element Attribute    xpath:${row}/td[2]/button    aria-expanded
    IF    '${expanded}' != 'true'    Click Button    xpath:${row}/td[2]/button
    Wait Until Element Is Visible    xpath:${row}/following-sibling::tr[1]/td/table    timeout=5s

Collapse Aide Row
    [Arguments]    ${row}
    ${expanded}=    Get Element Attribute    xpath:${row}/td[2]/button    aria-expanded
    IF    '${expanded}' == 'true'    Click Button    xpath:${row}/td[2]/button

Read Paid Booking Codes
    [Documentation]    Booking codes listed under every Manong in the selected payroll.
    @{codes}=    Create List
    ${count}=    Get Element Count    xpath:${AIDE_ROWS}
    FOR    ${i}    IN RANGE    1    ${count} + 1
        ${row}=    Aide Row    ${i}
        Expand Aide Row    ${row}
        ${bookings}=    Booking Rows Of    ${row}
        ${booking_count}=    Get Element Count    xpath:${bookings}
        FOR    ${j}    IN RANGE    1    ${booking_count} + 1
            ${code}=    Get Text    xpath:(${bookings})[${j}]/td[2]/span[1]
            Append To List    ${codes}    ${code}
        END
        Collapse Aide Row    ${row}
    END
    RETURN    ${codes}

Excluded List Should Have Loaded
    Page Should Not Contain Element    xpath:${EXCLUSIONS}/p[contains(@class, 'amber')]
    ...    message=The "Excluded from this run" list showed an error instead of loading.

Read Excluded Bookings
    [Documentation]    Booking code -> reason for every entry under "Excluded from this run".
    Excluded List Should Have Loaded
    &{excluded}=    Create Dictionary
    ${count}=    Get Element Count    xpath:${EXCLUDED_ITEMS}
    FOR    ${i}    IN RANGE    1    ${count} + 1
        ${code}=    Get Text    xpath:(${EXCLUDED_ITEMS})[${i}]/div/span[1]
        ${reason}=    Get Text    xpath:(${EXCLUDED_ITEMS})[${i}]/span
        Set To Dictionary    ${excluded}    ${code}    ${reason}
    END
    RETURN    ${excluded}

Open Process Dialog For Row
    [Arguments]    ${row}
    Click Button    xpath:${row}/td[8]/button[normalize-space()='Mark processed']
    Wait Until Element Is Visible    xpath:${PROCESS_DIALOG}    timeout=5s

Dialog Amount
    [Documentation]    The peso amount quoted in the open "Confirm Processed" dialog.
    ${text}=    Get Text    xpath:${PROCESS_DIALOG}//p
    ${matches}=    Get Regexp Matches    ${text}    \\((₱[0-9,]+\\.[0-9]{2})\\)    1
    Should Not Be Empty    ${matches}    msg=No amount found in the dialog text: ${text}
    ${amount}=    Money Value    ${matches}[0]
    RETURN    ${amount}

Confirm Processing With Reference
    [Arguments]    ${reference}
    Input Text    xpath:${PROCESS_DIALOG}//input[@type='text']    ${reference}
    Click Button    xpath:${PROCESS_DIALOG}//button[@type='submit']
    FOR    ${_}    IN RANGE    50
        ${refused}=    Get Element Count    xpath:${ACTION_ERROR}
        IF    ${refused} > 0
            ${message}=    Get Text    xpath:${ACTION_ERROR}
            Fail    Processing was refused: ${message}
        END
        ${open}=    Get Element Count    xpath:${PROCESS_DIALOG}
        IF    ${open} == 0    BREAK
        Sleep    300ms
    END
    Page Should Not Contain Element    xpath:${PROCESS_DIALOG}    message=The confirm dialog did not close.
    Wait For Details Refresh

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

Open Create Payroll Form
    [Arguments]    ${start}    ${end}    ${auto_assign}=${FALSE}
    Click Button    xpath://button[normalize-space()='+ New Payroll']
    Wait Until Element Is Visible    xpath:${CREATE_DIALOG}
    Set Date Field    xpath:${CREATE_DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='Start Date']]    ${start}
    Set Date Field    xpath:${CREATE_DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='End Date']]    ${end}
    IF    ${auto_assign}
        Select Checkbox    xpath:${CREATE_DIALOG}//input[@type='checkbox']
    ELSE
        Unselect Checkbox    xpath:${CREATE_DIALOG}//input[@type='checkbox']
    END

Payroll Row For Dates
    [Arguments]    ${start}    ${end}
    ${range}=    Execute Javascript
    ...    const formatter = new Intl.DateTimeFormat('en-PH', { month: 'short', day: 'numeric', year: 'numeric' });
    ...    return Array.from(arguments, date => formatter.format(new Date(date + 'T00:00:00'))).join(' - ');
    ...    ARGUMENTS    ${start}    ${end}
    RETURN    xpath:${RUN_ROWS}\[td[2][normalize-space()='${range}']]

Delete Empty Draft For Dates
    [Documentation]    Cleanup: removes the empty draft a test created for these dates, if it is still there.
    [Arguments]    ${start}    ${end}
    Reset Payroll Page
    ${row}=    Payroll Row For Dates    ${start}    ${end}
    ${exists}=    Get Element Count    ${row}
    IF    ${exists} > 0
        ${code}=    Get Text    ${row}/td[1]
        Select Payroll    ${code}
        Click Button    xpath:${DELETE_BUTTON}
        Wait Until Page Does Not Contain Element    ${row}    timeout=15s
    END
