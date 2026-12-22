SELECT
    id AS claim_id,
    patientid AS patient_id,
    appointmentid AS enc_id,
    providerid AS provider_id,
    -- '0' means no insurance: use the 'No Insurance' payer id, as encounters do
    CASE
        WHEN primarypatientinsuranceid = '0' THEN 'b1c428d6-4f07-31e0-90f0-68ffa6ff8c76'
        ELSE primarypatientinsuranceid
    END AS primary_payer_id,
    CASE
        WHEN secondarypatientinsuranceid = '0' THEN 'b1c428d6-4f07-31e0-90f0-68ffa6ff8c76'
        ELSE secondarypatientinsuranceid
    END AS secondary_payer_id,
    departmentid AS department_id,
    CASE healthcareclaimtypeid1
        WHEN 1 THEN 'Professional'
        WHEN 2 THEN 'Institutional'
    END AS primary_payer_claim_type,
    CASE healthcareclaimtypeid2
        WHEN 0 THEN 'No Claim'
        WHEN 1 THEN 'Professional'
        WHEN 2 THEN 'Institutional'
    END AS secondary_payer_claim_type,
    {{ capitalize_value('status1') }} AS primary_payer_status,
    {{ capitalize_value('status2') }} AS secondary_payer_status,
    {{ capitalize_value('statusp') }} AS patient_status,
    outstanding1 AS primary_payer_amount_owed,
    outstanding2 AS secondary_payer_amount_owed,
    outstandingp AS patient_amount_owed,
    CAST(diagnosis1 AS STRING) AS diagnosis_code_1,
    CAST(diagnosis2 AS STRING) AS diagnosis_code_2,
    CAST(diagnosis3 AS STRING) AS diagnosis_code_3,
    CAST(diagnosis4 AS STRING) AS diagnosis_code_4,
    CAST(diagnosis5 AS STRING) AS diagnosis_code_5,
    CAST(diagnosis6 AS STRING) AS diagnosis_code_6,
    CAST(diagnosis7 AS STRING) AS diagnosis_code_7,
    CAST(diagnosis8 AS STRING) AS diagnosis_code_8,
    currentillnessdate AS illness_start_ts,
    CAST(currentillnessdate AS DATE) AS illness_start_date,
    servicedate AS service_ts,
    CAST(servicedate AS DATE) AS service_date,
    DATE_FORMAT(servicedate, 'HH:mm:ss') AS service_time,
    lastbilleddate1 AS primary_payer_last_billed_ts,
    CAST(lastbilleddate1 AS DATE) AS primary_payer_last_billed_date,
    lastbilleddate2 AS secondary_payer_last_billed_ts,
    CAST(lastbilleddate2 AS DATE) AS secondary_payer_last_billed_date,
    lastbilleddatep AS patient_last_billed_ts,
    CAST(lastbilleddatep AS DATE) AS patient_last_billed_date,
    loaded_at
FROM {{ source('bronze', 'claims') }}
