*** Settings ***
Resource          ../resources/common.robot
Library           Collections
Library           String
Test Setup        Open Assigned QA Complaint
Test Teardown     Close All Browsers
Test Tags         D06

*** Variables ***
${VALID_USER}       jwuckert
${VALID_PASS}       TestPass123!
${ASSIGNED_CASE_CODES}    xpath://tbody/tr[td[5]//span[normalize-space()="Open" or normalize-space()="In Review" or normalize-space()="Resolved"]][td[6][normalize-space()!="" and normalize-space()!="Unassigned"]]/td[1]/div[starts-with(normalize-space(), "TKT-")]
${CLOSE_DRAWER}     css:aside button[aria-label="Close case panel"]
${ASSIGNEE}         xpath://aside//header//span[contains(normalize-space(), ', assigned to')]/following-sibling::button
${SEARCH}           css:aside input[placeholder="Type employee name..."]
${OPTIONS}          xpath://aside//header//ul/li/button/span[1]
${NO_MATCH}         xpath://aside//header//ul/li[normalize-space()="No matching employee found."]

*** Test Cases ***
TC-D06-01 Assign A Complaint To Another Staff Member
    [Tags]    positive
    Open Employee Picker
    Wait Until Keyword Succeeds    15s    500ms    Find Employee Option    ${START_ASSIGNEE}
    ${name}=    Wait Until Keyword Succeeds    15s    500ms    Find Other Employee Name
    Set Test Variable    ${TARGET_ASSIGNEE}    ${name}
    ${target}=    Search For Employee    ${TARGET_ASSIGNEE}
    TRY
        Click Element    ${target}
        Wait Until Element Is Not Visible    ${SEARCH}    timeout=15s
        Wait Until Keyword Succeeds    15s    500ms    Assignee Should Be    ${TARGET_ASSIGNEE}
        Reload Page
        Open QA Complaint
        Wait Until Keyword Succeeds    15s    500ms    Assignee Should Be    ${TARGET_ASSIGNEE}
    FINALLY
        Restore Starting Assignee
    END

TC-D06-02 Unknown Employee Search Leaves Assignee Unchanged
    [Tags]    negative
    Open Employee Picker
    Wait Until Keyword Succeeds    15s    500ms    Find Employee Option    ${START_ASSIGNEE}
    ${suffix}=    Generate Random String    16    [LOWER][NUMBERS]
    Input Text    ${SEARCH}    QA nonexistent employee ${suffix}
    Wait Until Element Is Visible    ${NO_MATCH}    timeout=10s
    Page Should Not Contain Element    ${OPTIONS}
    Click Element    ${ASSIGNEE}
    Wait Until Element Is Not Visible    ${SEARCH}    timeout=10s
    Assignee Should Be    ${START_ASSIGNEE}

*** Keywords ***
Open Assigned QA Complaint
    Open Login Page
    Log In As Valid Admin
    Wait Until Element Is Visible    xpath://table[.//th[normalize-space()="Case"]]    timeout=15s
    Wait Until Element Is Not Visible    xpath://td[normalize-space()="Loading support tickets..."]    timeout=15s
    @{elements}=    Get WebElements    ${ASSIGNED_CASE_CODES}
    @{codes}=    Create List
    FOR    ${element}    IN    @{elements}
        ${code}=    Get Text    ${element}
        Append To List    ${codes}    ${code}
    END
    FOR    ${code}    IN    @{codes}
        Set Test Variable    ${CASE_ID}    ${code}
        Open QA Complaint
        ${disabled}=    Get Element Attribute    ${ASSIGNEE}    disabled
        IF    $disabled is None
            ${original}=    Get Text    xpath://tbody/tr[td[1]/div[normalize-space()="${code}"]]/td[6]
            Set Test Variable    ${START_ASSIGNEE}    ${original}
            Assignee Should Be    ${START_ASSIGNEE}
            RETURN
        END
        Click Button    ${CLOSE_DRAWER}
        Wait Until Element Is Not Visible    ${CLOSE_DRAWER}
    END
    Fail    D06 setup: no assigned TKT- ticket with an enabled assignment picker was found.

Find Other Employee Name
    @{options}=    Get WebElements    ${OPTIONS}
    FOR    ${option}    IN    @{options}
        ${name}=    Get Text    ${option}
        IF    $name and $name != $START_ASSIGNEE
            RETURN    ${name}
        END
    END
    Fail    D06 setup: the assignment picker needs another eligible employee.


Open QA Complaint
    ${row}=    Set Variable    xpath://tbody/tr[td[1]/div[normalize-space()="${CASE_ID}"]]
    Wait Until Element Is Visible    ${row}    timeout=15s
    Page Should Contain Element    ${row}    limit=1
    Click Element    ${row}
    Wait Until Element Is Visible    ${ASSIGNEE}    timeout=10s

Assignee Should Be
    [Arguments]    ${expected}
    ${label}=    Get Text    ${ASSIGNEE}
    ${name}=    Remove String    ${label}    ▾
    ${name}=    Strip String    ${name}
    Should Be Equal As Strings    ${name}    ${expected}

Open Employee Picker
    Wait Until Element Is Enabled    ${ASSIGNEE}    timeout=10s
    Click Element    ${ASSIGNEE}
    Wait Until Element Is Visible    ${SEARCH}    timeout=10s

Search For Employee
    [Arguments]    ${name}
    Input Text    ${SEARCH}    ${name}
    ${option}=    Wait Until Keyword Succeeds    15s    500ms    Find Employee Option    ${name}
    RETURN    ${option}

Find Employee Option
    [Arguments]    ${name}
    @{options}=    Get WebElements    ${OPTIONS}
    ${matches}=    Create List
    FOR    ${option}    IN    @{options}
        ${label}=    Get Text    ${option}
        IF    $label == $name
            Append To List    ${matches}    ${option}
        END
    END
    Length Should Be    ${matches}    1    Expected exactly one assignment option for ${name}.
    RETURN    ${matches}[0]

Restore Starting Assignee
    Reload Page
    Open QA Complaint
    ${already_restored}=    Run Keyword And Return Status    Assignee Should Be    ${START_ASSIGNEE}
    IF    not $already_restored
        Wait Until Keyword Succeeds    15s    500ms    Assignee Should Be    ${TARGET_ASSIGNEE}
        Open Employee Picker
        ${original}=    Search For Employee    ${START_ASSIGNEE}
        Click Element    ${original}
        Wait Until Element Is Not Visible    ${SEARCH}    timeout=15s
        Reload Page
        Open QA Complaint
        Assignee Should Be    ${START_ASSIGNEE}
    END
