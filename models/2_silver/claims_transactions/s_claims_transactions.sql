SELECT
    id AS txn_id,
    claimid AS claim_id,
    chargeid AS charge_id,
    patientid AS patient_id,
    appointmentid AS enc_id,
    providerid AS provider_id,
    placeofservice AS organization_id,
    departmentid AS department_id,
    CASE type
        WHEN 'CHARGE' THEN 'Charge'
        WHEN 'PAYMENT' THEN 'Payment'
        WHEN 'ADJUSTMENT' THEN 'Adjustment'
        WHEN 'TRANSFERIN' THEN 'Transfer In'
        WHEN 'TRANSFEROUT' THEN 'Transfer Out'
    END AS txn_type,
    -- each transaction type fills a different source column
    TRY_CAST(
        CASE type
            WHEN 'CHARGE' THEN amount
            WHEN 'PAYMENT' THEN payments
            WHEN 'ADJUSTMENT' THEN CAST(adjustments AS DOUBLE)
            WHEN 'TRANSFERIN' THEN transfers
            WHEN 'TRANSFEROUT' THEN transfers
        END 
    AS DECIMAL(12, 2)) AS txn_amount,
    TRY_CAST(outstanding AS DECIMAL(12, 2)) AS outstanding_amount,
    CASE method
        WHEN 'CC' THEN 'Credit Card'
        WHEN 'ECHECK' THEN 'eCheck'
        ELSE {{ capitalize_value('method') }}
    END AS payment_method,
    CASE transfertype
        WHEN '1' THEN 'Primary Payer'
        WHEN '2' THEN 'Secondary Payer'
        WHEN 'p' THEN 'Patient'
    END AS responsible_party,
    transferoutid AS transfer_out_charge_id,
    CAST(procedurecode AS STRING) AS procedure_code,
    {{ remove_unnecessary_whitespace('notes') }} AS txn_description,
    diagnosisref1 AS diagnosis_ref_1,
    diagnosisref2 AS diagnosis_ref_2,
    diagnosisref3 AS diagnosis_ref_3,
    diagnosisref4 AS diagnosis_ref_4,
    fromdate AS txn_start_ts,
    CAST(fromdate AS DATE) AS txn_start_date,
    DATE_FORMAT(fromdate, 'HH:mm:ss') AS txn_start_time,
    -- the 1970-01-01 epoch is a placeholder for a missing end date
    NULLIF(todate, TIMESTAMP '1970-01-01T00:00:00Z') AS txn_end_ts,
    CAST(NULLIF(todate, TIMESTAMP '1970-01-01T00:00:00Z') AS DATE) AS txn_end_date,
    DATE_FORMAT(NULLIF(todate, TIMESTAMP '1970-01-01T00:00:00Z'), 'HH:mm:ss') AS txn_end_time,
    loaded_at
FROM {{ source('bronze', 'claims_transactions') }}