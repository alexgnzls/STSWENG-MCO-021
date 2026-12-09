*** Settings ***
Library    SeleniumLibrary
Test Teardown    Close All Browsers

*** Variables ***
${BASE_URL}    http://127.0.0.1:5173
${BROWSER}     Chrome

*** Test Cases ***
Login Page Loads Successfully
    Open Browser    ${BASE_URL}    ${BROWSER}
    Set Window Size    1280    900
    Wait Until Element Is Visible    id:username    timeout=10s
    Page Should Contain Element    id:password
    Page Should Contain Element    css:button[type="submit"]
    Capture Page Screenshot