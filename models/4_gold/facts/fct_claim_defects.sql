{{ config(tags=['simulated']) }}

WITH detected AS (
    SELECT
        a.claim_id,
        a.patient_id,
        a.provider_id,
        a.primary_payer_id,
        a.secondary_payer_id,
        a.primary_payer_claim_type,
        a.secondary_payer_claim_type,
        a.enc_class,
        a.service_date,
        a.enc_start_date,
        a.enc_end_date,
        a.total_charged,
        a.total_paid,
        a.total_transferred_to_patient,
        a.requires_preauth,
        CASE
            WHEN a.bed_id <> 'NA' AND b.bed_id IS NULL THEN 'Bed not on insurer map'
            WHEN a.room_type = 'Single' AND a.plan_room_cover <> 'Single' THEN 'Room above plan cover'
            WHEN a.service_date NOT BETWEEN a.cover_start_date AND a.cover_end_date THEN 'No cover on service date'
            WHEN a.form_signed_date IS NULL THEN 'Form not signed'
            WHEN a.form_signed_date > a.service_date THEN 'Form signed after service'
            WHEN a.requires_preauth AND a.preauth_ref = 'NA' THEN 'No prior authorisation'
            WHEN a.requires_preauth AND a.preauth_date > a.service_date THEN 'Authorised after service'
            ELSE 'Clean'
        END AS detected_defect
    FROM {{ ref('int_claims_audit_base') }} AS a
    LEFT JOIN {{ ref('insurer_bed_map') }} AS b
        ON UPPER(a.bed_id) = UPPER(b.bed_id)
    WHERE a.is_insured
)

SELECT
    *,
    CASE WHEN detected_defect <> 'Clean' THEN total_charged ELSE 0 END AS amount_at_risk,
    CASE
        WHEN detected_defect <> 'Clean' THEN GREATEST(total_charged - total_paid, 0) -- GREATEST stops overpaid claims going negative.
        ELSE 0
    END AS amount_unpaid
FROM detected