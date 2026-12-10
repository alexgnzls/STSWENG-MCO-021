*** Settings ***
Documentation     D11 verifies payroll generation against eligible booking data discovered before creating the draft.
Resource          ../resources/payroll.robot
Test Teardown     Close All Browsers
Test Tags         D11    mutates-data

*** Variables ***
${D11_DIALOG}    xpath://div[@role='dialog' and @aria-label='Create payroll run...']

*** Test Cases ***
TC-D11-01 Generating Payroll Groups Eligible Services By Aide
    Open Payroll Page
    ${fixture}=    Discover D11 Payroll Data
    Skip If    not $fixture    No completed, payable, unassigned QA disbursements passed the D11 discovery checks.
    ${date}=    Set Variable    ${fixture}[date]
    ${expected}=    Set Variable    ${fixture}[groups]
    Log    D11 selected ${date} and expected services ${expected}
    ${label}=    Execute Javascript
    ...    return new Date(arguments[0] + 'T00:00:00').toLocaleDateString('en-PH', {month: 'short', day: 'numeric', year: 'numeric'});
    ...    ARGUMENTS    ${date}
    ${period_row}=    Set Variable    xpath:${RUN_ROWS}\[td[2][normalize-space()='${label} - ${label}']]
    Page Should Not Contain Element    ${period_row}    message=D11 payroll date ${date} is now in use.
    Create Payroll With Auto Assignment    ${date}
    Wait Until Element Is Visible    ${period_row}    timeout=15s
    Page Should Contain Element    ${period_row}    limit=1
    ${code}=    Get Text    ${period_row}/td[1]
    TRY
        Select Payroll    ${code}
        Payroll Status Should Be    ${code}    Draft
        Wait Until Keyword Succeeds    15s    500ms    Verify Generated Services    ${code}    ${expected}
    FINALLY
        Select Payroll    ${code}
        Payroll Status Should Be    ${code}    Draft
        Wait Until Keyword Succeeds    10s    250ms    Element Should Be Enabled    xpath:${DELETE_BUTTON}
        Click Below Header    xpath:${DELETE_BUTTON}
        Wait Until Page Does Not Contain Element    xpath:${RUN_ROWS}\[td[1][normalize-space()='${code}']]    timeout=15s
    END

*** Keywords ***
Discover D11 Payroll Data
    # Reuse the signed-in app client on the Vite QA server. Discovery only reads existing records.
    ${result}=    Execute Async Javascript
    ...    const done = arguments[arguments.length - 1];
    ...    (async () => {
    ...        const {supabase} = await import('/src/lib/supabase.js');
    ...        const {fetchPayrolls, formatName} = await import('/src/lib/payrollApi.js');
    ...        const payrolls = await fetchPayrolls();
    ...        const day = new Intl.DateTimeFormat('sv-SE', {timeZone: 'Asia/Manila', year: 'numeric', month: '2-digit', day: '2-digit'});
    ...        const byDay = new Map();
    ...        const batchSize = 500;
    ...        for (let offset = 0; ; offset += batchSize) {
    ...            const {data, error} = await supabase.from('adm_disbursements')
    ...                .select('disbursement_id,creation_date,aide:aide_aides(id,first_name,middle_name,last_name,suffix),booking:usr_bookings!inner(booking_code,status,payments:usr_payments(payment_status,paid_at),tickets:adm_tickets(ticket_status,action_needed,is_implemented,deletion_date),refunds:adm_refunds!adm_refunds_booking_id_fkey(refund_status,deletion_date))')
    ...                .is('payroll_id', null).is('processed_date', null).is('deletion_date', null)
    ...                .eq('booking.status', 'Completed')
    ...                .order('disbursement_id').range(offset, offset + batchSize - 1);
    ...            if (error) throw error;
    ...            for (const row of data) {
    ...                const date = day.format(new Date(row.creation_date));

    ...                const {booking, aide} = row;
    ...                if (!booking.payments.some(p => p.paid_at && ['paid', 'partially_refunded'].includes(p.payment_status?.toLowerCase()))) continue;
    ...                if (booking.tickets.some(t => !t.deletion_date && (['open', 'review'].includes(t.ticket_status?.toLowerCase()) ||
    ...                    (!t.is_implemented && ['refund_resident_deduct_aide', 'charge_resident_pay_aide', 'pay_aide_only'].includes(t.action_needed?.toLowerCase()))))) continue;
    ...                if (booking.refunds.some(r => !r.deletion_date && ['pending', 'approved'].includes(r.refund_status?.toLowerCase()))) continue;
    ...                if (!byDay.has(date)) byDay.set(date, new Map());
    ...                const groups = byDay.get(date);
    ...                const name = formatName(aide, aide?.id);
    ...                if (!groups.has(name)) groups.set(name, []);
    ...                groups.get(name).push(booking.booking_code);
    ...            }
    ...            if (data.length < batchSize) break;
    ...        }
    ...        if (!byDay.size) return done({fixture: null});
    ...        let date = [...byDay.keys()].sort().at(-1);
    ...        for (const run of [...payrolls].sort((left, right) => left.start_date.localeCompare(right.start_date))) {
    ...            if (run.start_date > date || run.end_date < date) continue;
    ...            const next = new Date(run.end_date + 'T00:00:00Z');
    ...            next.setUTCDate(next.getUTCDate() + 1);
    ...            date = next.toISOString().slice(0, 10);
    ...        }
    ...        const groups = new Map();
    ...        for (const services of byDay.values()) {
    ...            for (const [name, codes] of services) {
    ...                if (!groups.has(name)) groups.set(name, []);
    ...                groups.get(name).push(...codes);
    ...            }
    ...        }
    ...        done({fixture: {date, groups: Object.fromEntries(groups)}});
    ...    })().catch(error => done({error: error.message || String(error)}));
    Dictionary Should Not Contain Key    ${result}    error
    ...    msg=D11 discovery failed on the signed-in QA app: ${result}
    RETURN    ${result}[fixture]

Verify Generated Services
    [Arguments]    ${code}    ${expected}
    ${expected_count}=    Get Length    ${expected}
    ${actual_count}=    Get Element Count    xpath:${AIDE_ROWS}
    Should Be Equal As Integers    ${actual_count}    ${expected_count}
    ...    msg=Draft ${code} has ${actual_count} aide rows. Expected ${expected_count} from QA discovery: ${expected}
    @{seen}=    Create List
    FOR    ${index}    IN RANGE    1    ${actual_count} + 1
        ${row}=    Aide Row    ${index}
        ${name}=    Aide Name    ${row}
        List Should Not Contain Value    ${seen}    ${name}
        Append To List    ${seen}    ${name}
        Dictionary Should Contain Key    ${expected}    ${name}
        ${expected_codes}=    Get From Dictionary    ${expected}    ${name}
        Expand Aide Row    ${row}
        ${booking_rows}=    Booking Rows Of    ${row}
        @{elements}=    Get WebElements    xpath:${booking_rows}/td[2]/span[1]
        ${actual_codes}=    Evaluate    [element.text.strip() for element in $elements]
        Lists Should Be Equal    ${actual_codes}    ${expected_codes}    ignore_order=True
        ...    msg=Draft ${code}, aide ${name}: actual ${actual_codes}, expected ${expected_codes}
        Collapse Aide Row    ${row}
    END


Create Payroll With Auto Assignment
    [Arguments]    ${date}
    Click Below Header    xpath://button[normalize-space()='+ New Payroll']
    Wait Until Element Is Visible    ${D11_DIALOG}    timeout=10s
    Set Payroll Date    ${D11_DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='Start Date']]    ${date}
    Set Payroll Date    ${D11_DIALOG}//input[@type='date'][preceding-sibling::label[normalize-space()='End Date']]    ${date}
    Select Checkbox    ${D11_DIALOG}//input[@type='checkbox']
    Click Button    ${D11_DIALOG}//button[normalize-space()='Create draft']
    Wait Until Element Is Not Visible    ${D11_DIALOG}    timeout=15s

Set Payroll Date
    [Arguments]    ${locator}    ${date}
    ${input}=    Get WebElement    ${locator}
    Execute Javascript
    ...    const [input, date] = arguments;
    ...    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, date);
    ...    input.dispatchEvent(new Event('input', {bubbles: true}));
    ...    input.dispatchEvent(new Event('change', {bubbles: true}));
    ...    ARGUMENTS    ${input}    ${date}
    Element Attribute Value Should Be    ${locator}    value    ${date}


