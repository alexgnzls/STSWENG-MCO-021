*** Settings ***
Documentation     D04 - As a support administrator, I want to view the resident, aide,
...               booking, property, and transaction related to a complaint so that
...               I can understand the issue.
...
...               Written for the dev-web support table, where the Case cell holds the
...               ticket code plus a Resident/Aide badge, and the Category cell can hold an
...               action label under the category.
...
...               TC-D04-02 checks one known ticket. Its expected values come from
...               environment variables (D04_CASE_ID, D04_AIDE, ...) so DevOps can change
...               them in CI without editing this file. Any D04_ value left empty is not
...               checked; the actual values are always written to the log.
Resource          ../resources/common.robot
Test Setup        Open Support Cases
Test Teardown     Close All Browsers
Test Tags         D04

*** Variables ***
${DRAWER}             xpath://aside[.//button[@aria-label="Close case panel"]]
${CLOSE_DRAWER}       xpath://button[@aria-label="Close case panel"]
# A real ticket row has 7 cells; the "Loading..." and "No cases" rows have only 1.
${TICKET_ROWS}        xpath://tbody/tr[count(td)=7]
<<<<<<< HEAD
@{LINK_LABELS}        Resident    Aide    Booking    jarvisWUCKERT.supportProperty    Transaction
=======
@{LINK_LABELS}        Resident    Aide    Booking    Property    Transaction
>>>>>>> 3d2489127c5032ccc7a71e010a9f1e9ef02f009d
${UUID_PATTERN}       ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-

# Known ticket for TC-D04-02. Defaults match the shared database as of 5 Dec 2026.
${CASE_ID}                 %{D04_CASE_ID=TKT-1012-20261122}
${EXPECTED_CATEGORY}       %{D04_CATEGORY=Aide Behavior}
${EXPECTED_COMPLAINT}      %{D04_COMPLAINT=Low water pressure reported after bidet valve replacement.}
${EXPECTED_RESIDENT}       %{D04_RESIDENT=}
${EXPECTED_AIDE}           %{D04_AIDE=Ryan Nathan Paguila III.}
${EXPECTED_BOOKING}        %{D04_BOOKING=}
${EXPECTED_PROPERTY}       %{D04_PROPERTY=}
${EXPECTED_TRANSACTION}    %{D04_TRANSACTION=}

*** Test Cases ***
TC-D04-01: Opening a ticket shows all five linked record types
    [Tags]    positive
    Open Ticket At Row    1
    Element Should Contain    ${DRAWER}    Linked records
    FOR    ${label}    IN    @{LINK_LABELS}
        Page Should Contain Element    ${DRAWER}//dt[normalize-space()="${label}"]
        ...    message=The "${label}" row is missing from Linked records
    END

TC-D04-02: A known ticket shows its category, complaint and linked records
    [Tags]    positive
    ${row}=    Set Variable    xpath://tbody/tr[td[1]/div[1][normalize-space()="${CASE_ID}"]]
    ${found}=    Run Keyword And Return Status    Page Should Contain Element    ${row}
    Skip If    not ${found}    Ticket ${CASE_ID} is not in the list. If the database was re-seeded, set D04_CASE_ID (and the other D04_ values) to a ticket that exists.
    Page Should Contain Element    ${row}    limit=1    message=More than one row has the case code ${CASE_ID}
    Click Element    ${row}
    Wait Until Element Is Visible    ${DRAWER}    timeout=10s
    Element Text Should Be    ${DRAWER}//h2    ${CASE_ID}
    &{expected}=    Create Dictionary
    ...    Resident=${EXPECTED_RESIDENT}    Aide=${EXPECTED_AIDE}    Booking=${EXPECTED_BOOKING}
    ...    Property=${EXPECTED_PROPERTY}    Transaction=${EXPECTED_TRANSACTION}
    FOR    ${label}    IN    @{LINK_LABELS}
        ${actual}=    Get Linked Record    ${label}
        Log    ${CASE_ID} ${label}: ${actual}
        IF    $expected[$label]
            Run Keyword And Continue On Failure    Should Be Equal    ${actual}    ${expected}[${label}]
            ...    msg=${label} shows "${actual}", expected "${expected}[${label}]"    values=False
        END
    END
    Run Keyword And Continue On Failure    Element Should Contain    ${DRAWER}//header    ${EXPECTED_CATEGORY}
    ...    message=The panel header does not show the category "${EXPECTED_CATEGORY}"
    Run Keyword And Continue On Failure    Element Should Contain    ${DRAWER}    ${EXPECTED_COMPLAINT}
    ...    message=The complaint does not contain "${EXPECTED_COMPLAINT}"

TC-D04-03: No ticket shows a missing or raw-ID linked record
    [Tags]    negative    known-bug    robot:skip-on-failure
    [Documentation]    Opens every ticket and checks that all five linked records show a
    ...                readable value, not an empty field, "N/A", or a raw UUID. Lists every
    ...                problem it finds, not just the first.
    ...                Known bug (5 Dec 2026): some seed tickets still lack a linked resident,
    ...                booking or condo address (TKT-1021-20261123 showed Property = N/A, and the
    ...                legacy TKT-1000-202611xx tickets have no links). Remove the known-bug and
    ...                robot:skip-on-failure tags once every ticket shows all five records.
    ${rows}=    Get Element Count    ${TICKET_ROWS}
    ${end}=     Evaluate    ${rows} + 1
    FOR    ${i}    IN RANGE    1    ${end}
        ${code}=    Open Ticket At Row    ${i}
        FOR    ${label}    IN    @{LINK_LABELS}
            ${value}=    Get Linked Record    ${label}
            Run Keyword And Continue On Failure    Linked Record Should Be Readable    ${code}    ${label}    ${value}
        END
        Close Case Drawer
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
    [Documentation]    Fixed on dev-web (5 Dec 2026): the panel header now shows the ticket
    ...                code. This test now guards against that bug coming back.
    ${code}=    Open Ticket At Row    1
    Element Text Should Be    ${DRAWER}//h2    ${code}

*** Keywords ***
Open Support Cases
    Open Login Page
    Log In As Valid Admin
    Wait Until Page Contains Element    ${TICKET_ROWS}    timeout=15s
    ...    error=No support tickets loaded. Check the Supabase keys in .env.local and that tickets exist.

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
    Should Not Be Equal        ${value}    N/A    msg=${code}: ${label} shows N/A    values=False
    Should Not Match Regexp    ${value}    ${UUID_PATTERN}    msg=${code}: ${label} shows a raw ID (${value})    values=False

Close Case Drawer
    Click Button    ${CLOSE_DRAWER}
    Wait Until Page Does Not Contain Element    ${DRAWER}    timeout=5s
