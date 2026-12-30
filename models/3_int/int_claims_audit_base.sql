{{ config(tags=['simulated']) }}

WITH agg_claims_txn AS (
    SELECT
        claim_id,
        SUM(CASE WHEN txn_type = 'Charge' THEN txn_amount END) AS total_charged,
        SUM(CASE WHEN txn_type = 'Payment' THEN txn_amount END) AS total_paid,
        SUM(CASE WHEN txn_type = 'Transfer In' AND responsible_party = 'Patient' THEN txn_amount END) AS total_transferred_to_patient
    FROM {{ ref('s_claims_transactions') }}
    GROUP BY claim_id
),

-- Simulate that claims with charged amounts above a threshold need prior authorization
preauth_claims AS (
    SELECT DISTINCT
        claim_id
    FROM {{ ref('s_claims_transactions') }}
    WHERE txn_type = 'Charge'
    AND txn_amount > {{ var('preauth_charge_threshold') }}
),

base AS (
    SELECT
        c.claim_id,
        c.patient_id,
        c.provider_id,
        c.primary_payer_id,
        c.secondary_payer_id,
        COALESCE(c.primary_payer_id, '{{ var("no_insurance_payer_id") }}') <> '{{ var("no_insurance_payer_id") }}'
            OR COALESCE(c.secondary_payer_id, '{{ var("no_insurance_payer_id") }}') <> '{{ var("no_insurance_payer_id") }}'
        AS is_insured,
        c.primary_payer_claim_type,
        c.secondary_payer_claim_type,
        c.service_date,
        e.enc_start_date,
        e.enc_end_date,
        e.enc_class,
        COALESCE(t.total_charged, 0) AS total_charged,
        COALESCE(t.total_paid, 0) AS total_paid,
        COALESCE(t.total_transferred_to_patient, 0) AS total_transferred_to_patient,
        pa.claim_id IS NOT NULL AS requires_preauth,
        PMOD(XXHASH64(c.claim_id), 100) AS bucket
    FROM {{ ref('s_claims') }} c
    LEFT JOIN {{ ref('s_encounter_journeys') }} e
        ON c.enc_id = e.enc_id
    LEFT JOIN agg_claims_txn t
        ON c.claim_id = t.claim_id
    LEFT JOIN preauth_claims AS pa -- LEFT JOIN keeps every claim. A claim with no matching line gets null from preauth_claims, so requires_preauth is false.
        ON c.claim_id = pa.claim_id
),

planted AS (
    SELECT
        *,
        CASE
            WHEN NOT is_insured THEN 'NA'
            WHEN bucket < 5 AND enc_class = 'Inpatient' THEN 'Bed not on insurer map'
            WHEN bucket BETWEEN 5 AND 9 AND enc_class = 'Inpatient' THEN 'Room above plan cover'
            WHEN bucket BETWEEN 10 AND 14 THEN 'No cover on service date'
            WHEN bucket BETWEEN 15 AND 19 THEN 'Form not signed'
            WHEN bucket BETWEEN 20 AND 24 THEN 'Form signed after service'
            WHEN bucket BETWEEN 25 AND 29 AND requires_preauth THEN 'No prior authorisation'
            WHEN bucket BETWEEN 30 AND 34 AND requires_preauth THEN 'Authorised after service'
        END AS planted_fault
    FROM base
)

SELECT
    * EXCEPT (bucket),

    CASE
        WHEN enc_class <> 'Inpatient' THEN 'NA'
        WHEN planted_fault = 'Bed not on insurer map' THEN 'SURGE-01'
        ELSE CONCAT('BED-', LPAD(CAST(PMOD(XXHASH64(claim_id, 'bed'), 40) AS STRING), 2, '0'))
    END AS bed_id,

    CASE
        WHEN enc_class <> 'Inpatient' THEN 'NA'
        WHEN planted_fault = 'Room above plan cover' THEN 'Single'
        WHEN PMOD(XXHASH64(claim_id, 'room'), 2) = 0 THEN 'Single'
        ELSE 'Multi'
    END AS room_type,

    CASE 
        WHEN enc_class <> 'Inpatient' THEN 'NA'
        WHEN planted_fault = 'Room above plan cover' THEN 'Multi' 
        ELSE 'Single' 
    END AS plan_room_cover,

    CASE
        WHEN planted_fault = 'No cover on service date' THEN DATE_ADD(service_date, 1)
        ELSE DATE_SUB(service_date, 150)
    END AS cover_start_date,
    DATE_ADD(cover_start_date, 364) AS cover_end_date,

    CASE
        WHEN planted_fault = 'Form not signed' THEN NULL
        WHEN planted_fault = 'Form signed after service' THEN DATE_ADD(service_date, 5)
        ELSE service_date
    END AS form_signed_date,

    CASE
        WHEN NOT requires_preauth OR planted_fault = 'No prior authorisation' THEN 'NA'
        ELSE CONCAT('PA-', CAST(PMOD(XXHASH64(claim_id, 'pa'), 900000) + 100000 AS STRING))
    END AS preauth_ref,

    CASE
        WHEN NOT requires_preauth OR planted_fault = 'No prior authorisation' THEN NULL
        WHEN planted_fault = 'Authorised after service' THEN DATE_ADD(service_date, 3)
        ELSE DATE_SUB(service_date, 7)
    END AS preauth_date
FROM planted