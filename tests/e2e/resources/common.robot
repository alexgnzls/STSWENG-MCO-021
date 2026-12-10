*** Settings ***
Library    SeleniumLibrary

*** Variables ***
${QA_SUPPORT_USER}         jwuckert
${QA_DISBURSEMENT_USER}    cmendoza
${QA_PASSWORD}             TestPass123!
${BASE_URL}        http://localhost:5173
${BROWSER}         Chrome
${VALID_USER}      cvillanueva
${VALID_DISPLAY_NAME}   Camille Villanueva
${VALID_PASS}      TestPass123!
${WRONG_PASS}      wrongpass999
${UNKNOWN_USER}    qa.unregistered.021
${CASE_DRAWER}    xpath://aside[.//button[@aria-label="Close case panel"]]

*** Keywords ***
Open Login Page
    Open Browser    ${BASE_URL}    ${BROWSER}
    Set Window Size    1280    900
    Wait Until Element Is Visible    css:button[type="submit"]    timeout=10s

Log In With
    [Arguments]    ${username}    ${password}
    Input Text        id:username    ${username}
    Input Password    id:password    ${password}
    Click Button      css:button[type="submit"]

Log In As Valid Admin
    [Arguments]    ${username}=${VALID_USER}    ${password}=${VALID_PASS}
    Log In With    ${username}    ${password}
    Wait Until Element Contains    css:header h1    Support cases    timeout=10s

Login Should Be Refused
    Page Should Contain                Sign in
    Page Should Contain                Enter your administrator credentials to continue.
    Page Should Contain Element        css:button[type="submit"]
    Page Should Not Contain Element    css:header h1