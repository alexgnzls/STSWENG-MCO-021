*** Settings ***
Resource          ../resources/common.robot
Test Setup        Open Login Page And Sign In
Test Teardown     Close All Browsers
Test Tags         D07

*** Variables ***
${CLOSE_DRAWER}  css:aside button[aria-label="Close case panel"]
${DRAWER}        css:aside:has(button[aria-label="Close case panel"])
${RESOLUTION}    css:aside textarea[placeholder="Describe how the issue was resolved"]
${ASSIGNEE}      xpath://aside//header//span[contains(normalize-space(), ', assigned to')]/following-sibling::button

*** Test Cases ***
TC-D07-01 Starting Review Assigns An Unassigned Case To The Admin
    [Tags]    positive
    ${id}=    Open First QA Case    Open    [td[6][normalize-space()="Unassigned"]]
    Set Suite Variable    \${REVIEW_CASE_ID}    ${id}
    Element Should Contain    ${ASSIGNEE}    Unassigned
    Click Button    xpath://aside//footer/button[normalize-space()="Start review"]
    Wait Until Case Status Is    In Review
    Wait Until Element Contains    ${ASSIGNEE}    ${VALID_DISPLAY_NAME}    timeout=15s
    Reload Page
    Open QA Case    ${id}    In Review
    Element Should Contain    ${ASSIGNEE}    ${VALID_DISPLAY_NAME}

TC-D07-02 A Case Cannot Be Resolved Without A Resolution
    [Tags]    negative
    Open First QA Case    In Review    require_blank_resolution=${TRUE}
    ${button}=    Set Variable    xpath://aside//footer/button[normalize-space()="Resolve case"]
    Element Attribute Value Should Be    ${RESOLUTION}    value    ${EMPTY}
    Element Should Be Disabled    ${button}
    Input Text    ${RESOLUTION}    ${SPACE}${SPACE}${SPACE}
    Element Should Be Disabled    ${button}
    Input Text    ${RESOLUTION}    QA validation text
    Element Should Be Enabled    ${button}

TC-D07-03 A Case Can Be Resolved And Closed With A Documented Resolution
    [Tags]    positive
    ${review_case}=    Get Variable Value    \${REVIEW_CASE_ID}    ${EMPTY}
    ${id}=    Open First QA Case    Open    exclude=${review_case}
    ${text}=    Set Variable    QA D07 resolution recorded after verifying the complaint.
    Click Button    xpath://aside//footer/button[normalize-space()="Start review"]
    Wait Until Case Status Is    In Review
    Input Text    ${RESOLUTION}    ${text}
    Click Button    xpath://aside//footer/button[normalize-space()="Resolve case"]
    Wait Until Case Status Is    Resolved
    Element Should Be Disabled    ${RESOLUTION}
    Element Attribute Value Should Be    ${RESOLUTION}    value    ${text}
    Click Button    xpath://aside//footer/button[normalize-space()="Close case"]
    Wait Until Case Status Is    Closed
    Reload Page
    Open QA Case    ${id}    Closed
    Element Attribute Value Should Be    ${RESOLUTION}    value    ${text}
    Element Should Contain    ${DRAWER}    This case is closed and kept in the support history.

TC-D07-04 A Closed Case Has No Editing Actions
    [Tags]    negative
    Open First QA Case    Closed
    Element Should Be Disabled    ${ASSIGNEE}
    Element Should Be Disabled    ${RESOLUTION}
    Page Should Not Contain Element    css:aside input[placeholder="Add a note or response"]
    FOR    ${action}    IN    Start review    Resolve case    Close case    Add note
        Page Should Not Contain Element    xpath://aside//button[normalize-space()="${action}"]
    END
    Element Should Contain    ${DRAWER}    This case is closed and kept in the support history.

*** Keywords ***
Open Login Page And Sign In
    Open Login Page
    Log In As Valid Admin    ${QA_SUPPORT_USER}    ${QA_PASSWORD}

Open First QA Case
    [Arguments]    ${status}    ${row_filter}=${EMPTY}    ${exclude}=${EMPTY}    ${require_blank_resolution}=${FALSE}
    Wait Until Element Is Visible    xpath://table[.//th[normalize-space()="Case"]]    timeout=15s
    Wait Until Element Is Not Visible    xpath://td[normalize-space()="Loading support tickets..."]    timeout=15s
    ${codes}=    Set Variable    xpath://tbody/tr[td[5]//span[normalize-space()="${status}"]]${row_filter}/td[1]/div[starts-with(normalize-space(), "TKT-") and normalize-space()!="${exclude}"]
    @{matches}=    Get WebElements    ${codes}
    @{ids}=    Evaluate    [element.text for element in $matches]
    FOR    ${id}    IN    @{ids}
        Open QA Case    ${id}    ${status}
        IF    not $require_blank_resolution
            RETURN    ${id}
        END
        ${value}=    Get Element Attribute    ${RESOLUTION}    value
        IF    $value == ''
            RETURN    ${id}
        END
        Click Button    ${CLOSE_DRAWER}
        Wait Until Element Is Not Visible    ${DRAWER}
    END
    Fail    D07 setup: no eligible ${status} TKT- ticket found (filter=${row_filter}, excluded=${exclude}, blank resolution required=${require_blank_resolution}).

Open QA Case
    [Arguments]    ${id}    ${status}
    ${row}=    Set Variable    xpath://tbody/tr[td[1]/div[normalize-space()="${id}"]]
    Wait Until Element Is Visible    ${row}    timeout=15s
    Page Should Contain Element    ${row}    limit=1
    Click Element    ${row}
    Wait Until Element Is Visible    ${DRAWER}    timeout=10s
    Wait Until Case Status Is    ${status}

Wait Until Case Status Is
    [Arguments]    ${status}
    Wait Until Element Is Visible    xpath://aside//header//h2/following-sibling::*[normalize-space()="${status}"]    timeout=15s
