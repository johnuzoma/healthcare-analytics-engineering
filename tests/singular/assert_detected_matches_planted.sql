{{ config(tags=['simulated']) }}

SELECT
    d.claim_id,
    d.detected_defect,
    a.planted_fault
FROM {{ ref('fct_claim_defects') }} AS d
INNER JOIN {{ ref('int_claims_audit_base') }} AS a
    ON d.claim_id = a.claim_id
WHERE d.detected_defect <> COALESCE(a.planted_fault, 'Clean')