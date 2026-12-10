*** Settings ***
Documentation     D04 - As a support administrator, I want to view the resident, aide,
...               booking, property, and transaction related to a complaint so that
...               I can understand the issue.
...
...               The tests work on whatever tickets are listed and do not depend on
...               specific ticket codes, so they keep working when the shared database is
...               re-seeded. They sign in with the default QA admin from common.robot
...               (VALID_USER), like D01; in CI that account comes from the QA secrets.
Resource          ../resources/common.robot
Library           Collections
Test Setup        Open Support Cases
Test Teardown     Close All Browsers
Test Tags         D04

*** Variables ***
${DRAWER}             xpath://aside[.//button[@aria-label="Close case panel"]]
${CLOSE_DRAWER}       xpath://aside//button[@aria-label="Close case panel"]
# A real ticket row has 7 cells; the "Loading..." and "No cases" rows have only 1.
${TICKET_ROWS}        xpath://tbody/tr[count(td)=7]
@{LINK_LABELS}        Resident    Aide    Booking    Property    Transaction
# Every complaint is filed against a booking, so these must always be filled in.
@{REQUIRED_LINKS}     Resident    Booking    Property
# An aide may not have accepted the booking yet, and it may be unpaid, so these can be N/A.
@{OPTIONAL_LINKS}     Aide    Transaction
${UUID_PATTERN}       ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-

*** Test Cases ***
TC-D04-01: Opening a ticket shows all five linked record types
    [Tags]    positive
    Open Ticket At Row    1
    Element Should Contain    ${DRAWER}    Linked records
    FOR    ${label}    IN    @{LINK_LABELS}
        Page Should Contain Element    ${DRAWER}//dt[normalize-space()="${label}"]
        ...    message=The "${label}" row is missing from Linked records
    END

TC-D04-02: Each ticket's panel shows the resident and booking from its table row
    [Tags]    positive
    [Documentation]    Opens every ticket and checks that the panel's Resident and Booking
    ...                match the ticket's row in the table, so the panel shows the records
    ...                of the complaint that was clicked. Lists every mismatch it finds.
    ${end}=    Get Ticket Count Plus One
    FOR    ${i}    IN RANGE    1    ${end}
        ${row_resident}=    Get Text    xpath:(//tbody/tr[count(td)=7])[${i}]/td[2]
        ${row_booking}=     Get Text    xpath:(//tbody/tr[count(td)=7])[${i}]/td[4]
        ${code}=    Open Ticket At Row    ${i}
        ${resident}=    Get Linked Record    Resident
        ${booking}=     Get Linked Record    Booking
        Run Keyword And Continue On Failure    Should Start With    ${resident}    ${row_resident}
        ...    msg=${code}: panel shows resident "${resident}" but the table shows "${row_resident}"    values=False
        Run Keyword And Continue On Failure    Should Be Equal    ${booking}    ${row_booking}
        ...    msg=${code}: panel shows booking "${booking}" but the table shows "${row_booking}"    values=False
        Close Case Drawer
    END

TC-D04-03: Every ticket shows readable linked records
    [Tags]    negative
    [Documentation]    Opens every ticket. Resident, Booking and Property must show a real
    ...                value. Aide and Transaction may show N/A, but never an empty value or
    ...                a raw ID, and each must show a real value on at least one ticket,
    ...                which proves the lookup itself works. Lists every problem it finds.
    ${end}=    Get Ticket Count Plus One
    &{real_values}=    Create Dictionary    Aide=${0}    Transaction=${0}
    FOR    ${i}    IN RANGE    1    ${end}
        ${code}=    Open Ticket At Row    ${i}
        FOR    ${label}    IN    @{LINK_LABELS}
            ${value}=    Get Linked Record    ${label}
            Run Keyword And Continue On Failure    Linked Record Should Be Readable    ${code}    ${label}    ${value}
            IF    $label in $OPTIONAL_LINKS and $value not in ('', 'N/A')
                ${count}=    Evaluate    $real_values[$label] + 1
                Set To Dictionary    ${real_values}    ${label}=${count}
            END
        END
        Close Case Drawer
    END
    FOR    ${label}    IN    @{OPTIONAL_LINKS}
        Run Keyword And Continue On Failure    Should Be True    $real_values[$label] > 0
        ...    msg=No ticket shows a real ${label}, so the ${label} lookup may be broken
    END

TC-D04-04: The complaint text is shown and the panel can be closed
    [Tags]    positive
    Open Ticket At Row    1
    ${complaint}=    Get Text    ${DRAWER}//h3[normalize-space()="Complaint"]/following-sibling::p
    Should Not Be Empty    ${complaint}    msg=The complaint description is empty
    Close Case Drawer
    Page Should Not Contain Element    ${DRAWER}

TC-D04-05: A ticket can be opened with the keyboard
    [Tags]    positive    accessibility
    ${code}=    Get Text    xpath:(//tbody/tr[count(td)=7])[1]/td[1]/div[1]
    Press Keys    xpath:(//tbody/tr[count(td)=7])[1]    RETURN
    Wait Until Element Is Visible    ${DRAWER}    timeout=10s
    Element Text Should Be    ${DRAWER}//h2    ${code}

TC-D04-06: The panel shows the same case code as the table
    [Tags]    positive
    ${code}=    Open Ticket At Row    1
    Element Text Should Be    ${DRAWER}//h2    ${code}

*** Keywords ***
Open Support Cases
    Open Login Page
    Log In As Valid Admin
    Wait Until Page Contains Element    ${TICKET_ROWS}    timeout=15s
    ...    error=No support tickets loaded. Check the Supabase keys in .env.local and that tickets exist.

Get Ticket Count Plus One
    [Documentation]    Returns the number of listed tickets + 1, for FOR ... IN RANGE 1 ${end}.
    ${rows}=    Get Element Count    ${TICKET_ROWS}
    Should Be True    ${rows} > 0    msg=No support tickets are listed
    ${end}=    Evaluate    ${rows} + 1
    RETURN    ${end}

Open Ticket At Row
    [Documentation]    Clicks the ticket in the given table row (1 = first), checks the panel
    ...                opened for that ticket (same category), and returns its case code.
    [Arguments]    ${row}
    ${cells}=       Set Variable    (//tbody/tr[count(td)=7])[${row}]
    ${code}=        Get Text    xpath:${cells}/td[1]/div[1]
    ${category}=    Get Text    xpath:${cells}/td[3]/div[1]
    Click Element    xpath:${cells}
    Wait Until Element Is Visible    ${DRAWER}    timeout=10s
    Element Should Contain    ${DRAWER}//header    ${category}
    RETURN    ${code}

Get Linked Record
    [Arguments]    ${label}
    ${value}=    Get Text    ${DRAWER}//dt[normalize-space()="${label}"]/following-sibling::dd
    RETURN    ${value}

Linked Record Should Be Readable
    [Arguments]    ${code}    ${label}    ${value}
    Should Not Be Empty        ${value}    msg=${code}: ${label} is empty
    Should Not Match Regexp    ${value}    ${UUID_PATTERN}    msg=${code}: ${label} shows a raw ID (${value})    values=False
    IF    $label in $REQUIRED_LINKS
        Should Not Be Equal    ${value}    N/A    msg=${code}: ${label} shows N/A    values=False
    END

Close Case Drawer
    Click Button    ${CLOSE_DRAWER}
    Wait Until Page Does Not Contain Element    ${DRAWER}    timeout=5s
