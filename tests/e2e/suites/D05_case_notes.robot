*** Settings ***
Resource         ../resources/common.robot
Library          String
Library          Collections
Test Setup       Open Editable QA Case
Test Teardown    Close All Browsers
Test Tags        D05

*** Variables ***
${EDITABLE_CASE_CODES}     xpath://tbody/tr[td[5]//span[normalize-space()="Open" or normalize-space()="In Review" or normalize-space()="Resolved"]]/td[1]/div[starts-with(normalize-space(), "TKT-")]
${CLOSE_DRAWER}     css:aside button[aria-label="Close case panel"]
${NOTE_BOX}     css:aside input[placeholder="Add a note or response"]
${ADD_NOTE}     xpath://aside//button[normalize-space()="Add note"]

*** Test Cases ***
TC-D05-01 Adding A Note Records It In Case History
    [Tags]    positive
    ${suffix}=    Generate Random String    12    [LOWER][NUMBERS]
    ${note}=    Set Variable    QA D05 follow-up ${suffix}
    ${entry}=    Set Variable    //aside//li[p[normalize-space()="${note}"]]
    Input Text    ${NOTE_BOX}    ${note}
    Click Button    ${ADD_NOTE}
    Wait Until Element Is Visible    xpath:${entry}    timeout=15s
    Textfield Value Should Be    ${NOTE_BOX}    ${EMPTY}
    Close All Browsers
    Open Login Page
    Log In As Valid Admin    ${QA_SUPPORT_USER}    ${QA_PASSWORD}
    Open Case By Code    ${CASE_ID}
    Wait Until Element Is Visible    xpath:${entry}    timeout=15s
    Page Should Contain Element    xpath:${entry}    limit=1
    ${metadata}=    Get Text    xpath:${entry}/p[2]
    Should Start With    ${metadata}    ${VALID_DISPLAY_NAME},
    Should Match Regexp    ${metadata}    ,.*[0-9]

TC-D05-02 Empty And Spaces-Only Notes Cannot Be Added
    [Tags]    negative
    Textfield Value Should Be    ${NOTE_BOX}    ${EMPTY}
    Element Should Be Disabled    ${ADD_NOTE}
    Input Text    ${NOTE_BOX}    ${SPACE}${SPACE}${SPACE}
    Element Should Be Disabled    ${ADD_NOTE}
    Input Text    ${NOTE_BOX}    QA validation
    Element Should Be Enabled    ${ADD_NOTE}

*** Keywords ***
Open Editable QA Case
    Open Login Page
    Log In As Valid Admin    ${QA_SUPPORT_USER}    ${QA_PASSWORD}
    Wait Until Element Is Visible    xpath://table[.//th[normalize-space()="Case"]]    timeout=15s
    Wait Until Element Is Not Visible    xpath://td[normalize-space()="Loading support tickets..."]    timeout=15s
    @{elements}=    Get WebElements    ${EDITABLE_CASE_CODES}
    @{codes}=    Create List
    FOR    ${element}    IN    @{elements}
        ${code}=    Get Text    ${element}
        Append To List    ${codes}    ${code}
    END
    FOR    ${code}    IN    @{codes}
        Open Case By Code    ${code}
        ${note_boxes}=    Get WebElements    ${NOTE_BOX}
        IF    $note_boxes and $note_boxes[0].is_displayed() and $note_boxes[0].is_enabled()
            Set Test Variable    ${CASE_ID}    ${code}
            RETURN
        END
        Click Button    ${CLOSE_DRAWER}
        Wait Until Element Is Not Visible    ${CLOSE_DRAWER}
    END
    Fail    D05 setup: no TKT- ticket with an editable note field was found.

Open Case By Code
    [Arguments]    ${code}
    ${row}=    Set Variable    xpath://tbody/tr[td[1]/div[normalize-space()="${code}"]]
    Wait Until Element Is Visible    ${row}    timeout=15s
    Page Should Contain Element    ${row}    limit=1
    Click Element    ${row}
    Wait Until Element Is Visible    ${CLOSE_DRAWER}    timeout=10s
